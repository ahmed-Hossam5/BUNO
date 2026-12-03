import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { readFileSync, realpathSync } from 'node:fs';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { tmpdir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';

import {
  Controller,
  Get,
  Module,
  UseGuards,
  ValidationPipe,
  type DynamicModule,
  type INestApplication,
} from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Test } from '@nestjs/testing';
import { hash } from 'bcryptjs';
import { eq } from 'drizzle-orm';
import { drizzle, type NodePgDatabase } from 'drizzle-orm/node-postgres';
import { migrate } from 'drizzle-orm/node-postgres/migrator';
import { Pool } from 'pg';
import request from 'supertest';
import { vi } from 'vitest';

import { DATABASE_CONNECTION } from '../src/database/database.constants.js';
import { auditLogs } from '../src/database/schema/audit-logs.schema.js';
import { authSessions } from '../src/database/schema/auth-sessions.schema.js';
import { ports } from '../src/database/schema/ports.schema.js';
import { stations } from '../src/database/schema/stations.schema.js';
import { users } from '../src/database/schema/users.schema.js';
import { AuditLogsModule } from '../src/modules/audit-logs/audit-logs.module.js';
import { AuthModule } from '../src/modules/auth/auth.module.js';
import { Roles } from '../src/modules/auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../src/modules/auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../src/modules/auth/guards/roles.guard.js';
import { FIREBASE_MESSAGING } from '../src/modules/notifications/firebase/firebase-admin.provider.js';
import { NotificationsModule } from '../src/modules/notifications/notifications.module.js';
import { PortsModule } from '../src/modules/ports/ports.module.js';

@Controller('auth-security-fixture/no-policy')
@UseGuards(JwtAuthGuard, RolesGuard)
class NoPolicyController {
  @Get()
  read() {
    return { reached: true };
  }
}

@Controller('auth-security-fixture/empty-policy')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN')
class EmptyPolicyController {
  @Get()
  @Roles()
  read() {
    return { reached: true };
  }
}

@Module({})
class TestDatabaseModule {
  static connect(db: NodePgDatabase, pool: Pool): DynamicModule {
    return {
      module: TestDatabaseModule,
      global: true,
      providers: [{ provide: DATABASE_CONNECTION, useValue: { db, pool } }],
      exports: [DATABASE_CONNECTION],
    };
  }
}

function verifyLocalCluster() {
  const connectionString = process.env.BUNO_AUTH_E2E_DATABASE_URL;
  const dataDirectory = process.env.BUNO_AUTH_E2E_DATA_DIRECTORY;
  const databaseName = process.env.BUNO_AUTH_E2E_DATABASE_NAME;
  const port = process.env.BUNO_AUTH_E2E_PORT;

  if (!connectionString || !dataDirectory || !databaseName || !port) {
    throw new Error('The dedicated authentication test database was not provisioned');
  }

  const url = new URL(connectionString);
  const directory = realpathSync(dataDirectory);
  const cluster = dirname(directory);
  const validLocation =
    dirname(cluster).toLowerCase() === realpathSync(tmpdir()).toLowerCase() &&
    /^buno-auth-e2e-[a-f0-9]{32}$/.test(basename(cluster)) &&
    basename(directory) === 'data';
  const validPort = /^\d+$/.test(port) && Number(port) > 1024 && Number(port) <= 65535 && port !== '5432';
  if (
    !validLocation ||
    !validPort ||
    url.protocol !== 'postgresql:' ||
    url.hostname !== '127.0.0.1' ||
    url.port !== port ||
    url.username !== 'buno_auth_test' ||
    !url.password ||
    url.pathname !== '/' + databaseName ||
    !/^buno_auth_e2e_[a-f0-9]{32}$/.test(databaseName) ||
    url.search ||
    url.hash
  ) {
    throw new Error('The PostgreSQL target is outside the dedicated test cluster');
  }

  const pidFile = readFileSync(join(directory, 'postmaster.pid'), 'utf8').split(/\r?\n/);
  if (
    !/^[1-9]\d*$/.test(pidFile[0]) ||
    resolve(pidFile[1]).toLowerCase() !== directory.toLowerCase() ||
    pidFile[3] !== port ||
    pidFile[5] !== '127.0.0.1' ||
    pidFile[7]?.trim() !== 'ready'
  ) {
    throw new Error('The dedicated PostgreSQL listener could not be verified');
  }
  process.kill(Number(pidFile[0]), 0);

  return { connectionString, databaseName, directory, port: Number(port) };
}

type Role = typeof users.$inferSelect.role;
type User = typeof users.$inferSelect;
type Session = typeof authSessions.$inferSelect;
type IssuedTokens = {
  sessionId: string;
  accessToken: string;
  refreshToken: string;
};
type OrderedAuthRoute = '/auth/refresh' | '/auth/logout';

const password = 'synthetic-auth-password';
const refreshHash = (token: string) => createHash('sha256').update(token).digest('hex');
const noEarlierThan = () => new Date(Date.now() - 5_000);

describe('Authentication and authorization security (isolated PostgreSQL)', () => {
  let app: INestApplication | undefined;
  let pool: Pool | undefined;
  let db: NodePgDatabase;
  let http: ReturnType<typeof request>;
  let jwt: JwtService;
  let passwordHash: string;
  let queuedRequest: {
    route: OrderedAuthRoute;
    signalArrival: () => void;
    released: Promise<void>;
  } | undefined;
  const signingSecret = randomBytes(48).toString('base64url');

  beforeAll(async () => {
    const target = verifyLocalCluster();
    pool = new Pool({ connectionString: target.connectionString, max: 8, connectionTimeoutMillis: 5_000 });

    const identity = await pool.query<{
      database_name: string;
      host: string;
      port: number;
      data_directory: string;
    }>(
      "SELECT current_database() AS database_name, host(inet_server_addr()) AS host, " +
      "inet_server_port() AS port, current_setting('data_directory') AS data_directory",
    );
    const actual = identity.rows[0];
    if (
      actual?.database_name !== target.databaseName ||
      actual.host !== '127.0.0.1' ||
      actual.port !== target.port ||
      realpathSync(actual.data_directory).toLowerCase() !== target.directory.toLowerCase()
    ) {
      throw new Error('Server identity differs from the dedicated PostgreSQL cluster');
    }

    db = drizzle({ client: pool });
    await migrate(db, { migrationsFolder: './drizzle' });
    passwordHash = await hash(password, 4);
  }, 60_000);

  beforeEach(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          ignoreEnvFile: true,
          skipProcessEnv: true,
          load: [() => ({ JWT_ACCESS_SECRET: signingSecret })],
        }),
        TestDatabaseModule.connect(db, pool!),
        AuthModule,
        AuditLogsModule,
        PortsModule,
        NotificationsModule,
      ],
      controllers: [NoPolicyController, EmptyPolicyController],
    })
      .overrideProvider(FIREBASE_MESSAGING)
      .useValue({ send: async () => 'synthetic-message-id', sendEach: async () => ({ responses: [] }) })
      .compile();

    app = moduleRef.createNestApplication({ logger: false });
    app.use((req: IncomingMessage, _res: ServerResponse, next: () => void) => {
      const queued = queuedRequest;
      if (req.method === 'POST' && queued && req.url === queued.route) {
        queuedRequest = undefined;
        queued.signalArrival();
        void queued.released.then(next);
        return;
      }
      next();
    });
    app.useGlobalPipes(new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }));
    await app.listen(0, '127.0.0.1');
    http = request(app.getHttpServer());
    jwt = app.get(JwtService);
  });

  afterEach(async () => {
    vi.restoreAllMocks();
    try {
      await app?.close();
    } finally {
      app = undefined;
    }
  });

  afterAll(async () => {
    await pool?.end();
  });

  async function seedUser(role: Role = 'CUSTOMER', isActive = true): Promise<User> {
    const id = randomUUID();
    const [user] = await db.insert(users).values({
      id,
      fullName: 'Synthetic auth user',
      email: id + '@example.invalid',
      passwordHash,
      role,
      isActive,
    }).returning();
    return user;
  }

  function login(email: string, suppliedPassword = password) {
    return http.post('/auth/login').send({ email, password: suppliedPassword });
  }

  function me(token?: string) {
    const request = http.get('/auth/me');
    return token ? request.set('Authorization', 'Bearer ' + token) : request;
  }

  function refresh(token: string) {
    return http.post('/auth/refresh').send({ refreshToken: token });
  }

  function logout(token: string) {
    return http.post('/auth/logout').set('Authorization', 'Bearer ' + token);
  }

  async function finishFirstAuthRequest<T>(
    route: OrderedAuthRoute,
    second: ReturnType<typeof refresh>,
    first: () => Promise<T>,
  ) {
    let signalArrival!: () => void;
    let release!: () => void;
    const arrived = new Promise<void>((resolve) => {
      signalArrival = resolve;
    });
    const released = new Promise<void>((resolve) => {
      release = resolve;
    });
    queuedRequest = { route, signalArrival, released };

    const response = second.timeout({ deadline: 4_000 }).then((result) => result);
    try {
      // Both requests reach the server, and this gate holds the second before any guard runs.
      await Promise.race([
        arrived,
        response.then(() => { throw new Error('Expected the request to be queued'); }),
      ]);
      const firstResult = await first();
      release();
      return { firstResult, secondResult: await response };
    } finally {
      queuedRequest = undefined;
      release();
      await response.catch(() => undefined);
    }
  }

  function sessionCount(userId?: string) {
    return userId ? db.$count(authSessions, eq(authSessions.userId, userId)) : db.$count(authSessions);
  }

  async function session(id: string): Promise<Session> {
    const [row] = await db.select().from(authSessions).where(eq(authSessions.id, id));
    if (!row) throw new Error('Expected a synthetic session row');
    return row;
  }

  async function issue(user: User): Promise<IssuedTokens> {
    const { body } = await login(user.email).expect(200);
    const claims = jwt.decode<{ sub: string; sid: string }>(body.accessToken);
    expect(claims.sub).toBe(user.id);
    return { sessionId: claims.sid, accessToken: body.accessToken, refreshToken: body.refreshToken };
  }

  async function expectSameSession(before: Session) {
    const after = await session(before.id);
    expect(after.userId).toBe(before.userId);
    expect(after.refreshTokenHash === before.refreshTokenHash).toBe(true);
    expect(after.expiresAt).toEqual(before.expiresAt);
    expect(after.revokedAt).toEqual(before.revokedAt);
    expect(after.lastUsedAt).toEqual(before.lastUsedAt);
    expect(after.updatedAt).toEqual(before.updatedAt);
  }

  async function expectRotation(before: Session, accessToken: string, refreshToken: string) {
    const after = await session(before.id);
    const claims = jwt.decode<{ sub: string; sid: string }>(accessToken);
    expect(claims.sid).toBe(before.id);
    expect(claims.sub).toBe(before.userId);
    expect(after.refreshTokenHash === before.refreshTokenHash).toBe(false);
    expect(after.refreshTokenHash === refreshHash(refreshToken)).toBe(true);
    expect(after.expiresAt.getTime()).toBeGreaterThan(before.expiresAt.getTime());
    expect(after.lastUsedAt).toBeInstanceOf(Date);
    expect(after.revokedAt).toBeNull();
  }

  async function waitForRefreshLock(blockerPid: number, row: 'user' | 'session') {
    const queryPattern = row === 'user'
      ? '%from "users"%for share%'
      : '%from "auth_sessions"%for update%';

    await vi.waitFor(async () => {
      const { rows: [result] } = await pool!.query<{ waiting: boolean }>(
        'select exists (select 1 from pg_stat_activity ' +
        "where datname = current_database() and wait_event_type = 'Lock' " +
        'and $1 = any(pg_blocking_pids(pid)) and query ilike $2) as waiting',
        [blockerPid, queryPattern],
      );
      expect(result.waiting).toBe(true);
    }, { timeout: 2_500, interval: 20 });
  }

  it('login creates one session and issues a 15-minute access token', async () => {
    const user = await seedUser();
    const { body } = await login(user.email).expect(200);
    const claims = jwt.decode<{ sub: string; sid: string; exp: number; iat: number }>(body.accessToken);
    expect(claims.sub).toBe(user.id);
    expect(claims.exp - claims.iat).toBe(900);
    expect(body.tokenType).toBe('Bearer');
    expect(body.expiresIn).toBe(900);
    expect(Object.keys(body.user).sort()).toEqual(['email', 'fullName', 'id', 'phone', 'role']);
    expect(await sessionCount(user.id)).toBe(1);

    const row = await session(claims.sid);
    expect(row.userId).toBe(user.id);
    expect(row.refreshTokenHash === refreshHash(body.refreshToken)).toBe(true);
    expect(row.revokedAt).toBeNull();
    expect(row.lastUsedAt).toBeNull();
    expect(row.expiresAt.toISOString()).toBe(body.refreshTokenExpiresAt);
    const remaining = row.expiresAt.getTime() - Date.now();
    expect(remaining).toBeGreaterThan(30 * 86_400_000 - 5_000);
    expect(remaining).toBeLessThanOrEqual(30 * 86_400_000);
  });

  it('login normalizes email case before selecting the account', async () => {
    const user = await seedUser();
    const { body } = await login(user.email.toUpperCase()).expect(200);
    expect(body.user.id).toBe(user.id);
    expect(await sessionCount(user.id)).toBe(1);
  });

  it.each(['wrong password', 'inactive account', 'nonexistent account'])(
    'login rejects %s with the generic credential error',
    async (scenario) => {
      const user = scenario === 'nonexistent account' ? undefined : await seedUser('CUSTOMER', scenario !== 'inactive account');
      const count = await sessionCount();
      const email = user?.email ?? randomUUID() + '@example.invalid';
      const response = await login(email, scenario === 'wrong password' ? 'synthetic-wrong-password' : password).expect(401);
      expect(response.body.message).toBe('Invalid email or password');
      expect(response.body.accessToken).toBeUndefined();
      expect(response.body.refreshToken).toBeUndefined();
      expect(await sessionCount()).toBe(count);
    },
  );

  it('login rejects an invalid DTO before creating a session', async () => {
    const count = await sessionCount();
    await http.post('/auth/login').send({ email: 'invalid-email' }).expect(400);
    expect(await sessionCount()).toBe(count);
  });

  it('login enforces the bcrypt UTF-8 byte boundary', async () => {
    const user = await seedUser();
    await login(user.email, 'é'.repeat(38)).expect(401);
    expect(await sessionCount(user.id)).toBe(0);
  });

  it('me returns the current customer profile and performs no session update', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const { body } = await me(issued.accessToken).expect(200);
    expect(Object.keys(body).sort()).toEqual(['createdAt', 'email', 'fullName', 'id', 'phone', 'role']);
    expect(body.id).toBe(user.id);
    expect(body.role).toBe('CUSTOMER');
    expect(body.email).toBe(user.email);
    await expectSameSession(before);
  });

  it('me rejects an absent bearer token', async () => {
    const count = await sessionCount();
    await me().expect(401);
    expect(await sessionCount()).toBe(count);
  });

  it('me rejects a token signed with an unrelated test key', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const invalid = jwt.sign({ sub: user.id, sid: issued.sessionId }, { secret: randomBytes(48).toString('base64url') });
    await me(invalid).expect(401);
    await expectSameSession(before);
  });

  it('me rejects an expired access token while its PostgreSQL session is live', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const expired = jwt.sign({ sub: user.id, sid: issued.sessionId }, { expiresIn: -60 });
    await me(expired).expect(401);
    await expectSameSession(before);
  });

  it.each(['sub', 'sid'] as const)('me rejects a missing %s claim', async (claim) => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const payload = claim === 'sub' ? { sid: issued.sessionId } : { sub: user.id };
    await me(jwt.sign(payload)).expect(401);
    await expectSameSession(before);
  });

  it.each(['sub', 'sid'] as const)('me rejects a non-string %s claim', async (claim) => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const payload = { sub: user.id, sid: issued.sessionId, [claim]: 0 };
    await me(jwt.sign(payload)).expect(401);
    await expectSameSession(before);
  });

  it.each(['sub', 'sid'] as const)('me rejects a malformed UUID %s before querying PostgreSQL', async (claim) => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const token = jwt.sign({ sub: user.id, sid: issued.sessionId, [claim]: 'not-a-uuid' });

    const query = vi.spyOn(pool!, 'query');
    try {
      await me(token).expect(401);
      expect(query).not.toHaveBeenCalled();
    } finally {
      query.mockRestore();
    }
    await expectSameSession(before);
  });

  it('me rejects a token without a corresponding PostgreSQL session', async () => {
    const user = await seedUser();
    await me(jwt.sign({ sub: user.id, sid: randomUUID() })).expect(401);
    expect(await sessionCount(user.id)).toBe(0);
  });

  it('me rejects an access token whose session no longer belongs to its user', async () => {
    const user = await seedUser();
    const other = await seedUser();
    const issued = await issue(user);
    await db.update(authSessions).set({ userId: other.id }).where(eq(authSessions.id, issued.sessionId));
    const before = await session(issued.sessionId);

    await me(issued.accessToken).expect(401);

    expect(await sessionCount(user.id)).toBe(0);
    expect(await sessionCount(other.id)).toBe(1);
    await expectSameSession(before);
  });

  it.each(['revoked', 'expired'] as const)('me rejects a %s PostgreSQL session', async (state) => {
    const user = await seedUser();
    const issued = await issue(user);
    await db.update(authSessions)
      .set(state === 'revoked' ? { revokedAt: noEarlierThan() } : { expiresAt: noEarlierThan() })
      .where(eq(authSessions.id, issued.sessionId));
    const before = await session(issued.sessionId);

    await me(issued.accessToken).expect(401);
    await expectSameSession(before);
  });

  it('me rejects a valid access token after its owner becomes inactive', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    await db.update(users).set({ isActive: false }).where(eq(users.id, user.id));

    await me(issued.accessToken).expect(401);
    await expectSameSession(before);
  });

  it('refresh rotates the hash and keeps the same user and session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    await db.update(authSessions).set({ expiresAt: new Date(Date.now() + 60_000) })
      .where(eq(authSessions.id, issued.sessionId));
    const before = await session(issued.sessionId);
    const { body } = await refresh(issued.refreshToken).expect(200);
    expect(await sessionCount(user.id)).toBe(1);
    await expectRotation(before, body.accessToken, body.refreshToken);
  });

  it('refresh rejects the previous token after rotation and accepts the current token', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const first = await refresh(issued.refreshToken).expect(200);
    const before = await session(issued.sessionId);

    await refresh(issued.refreshToken).expect(401);
    await expectSameSession(before);

    const second = await refresh(first.body.refreshToken).expect(200);
    const after = await session(issued.sessionId);
    expect(after.refreshTokenHash === refreshHash(second.body.refreshToken)).toBe(true);
    expect(await sessionCount(user.id)).toBe(1);
  });

  it.each(['revoked', 'expired'] as const)('refresh rejects a %s session', async (state) => {
    const user = await seedUser();
    const issued = await issue(user);
    await db.update(authSessions)
      .set(state === 'revoked' ? { revokedAt: noEarlierThan() } : { expiresAt: noEarlierThan() })
      .where(eq(authSessions.id, issued.sessionId));
    const before = await session(issued.sessionId);

    await refresh(issued.refreshToken).expect(401);
    await expectSameSession(before);
  });

  it('refresh rejects an unknown token without creating a session', async () => {
    const count = await sessionCount();
    await refresh(randomBytes(48).toString('base64url')).expect(401);
    expect(await sessionCount()).toBe(count);
  });

  it('concurrent refresh requests admit one rotation and reject the other', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const responses = await Promise.all([refresh(issued.refreshToken), refresh(issued.refreshToken)]);

    expect(responses.map(({ status }) => status).sort()).toEqual([200, 401]);
    const winner = responses.find(({ status }) => status === 200)!;
    const loser = responses.find(({ status }) => status === 401)!;
    expect(loser.body.accessToken).toBeUndefined();
    expect(loser.body.refreshToken).toBeUndefined();
    expect(winner.body.refreshToken === issued.refreshToken).toBe(false);
    expect((await session(issued.sessionId)).refreshTokenHash === refreshHash(winner.body.refreshToken)).toBe(true);
    expect((await session(issued.sessionId)).refreshTokenHash === before.refreshTokenHash).toBe(false);
    expect(await sessionCount(user.id)).toBe(1);
  });

  it('logout revokes access and refresh for the current session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);

    await logout(issued.accessToken).expect(200);
    const revoked = await session(issued.sessionId);
    expect(revoked.revokedAt).toBeInstanceOf(Date);
    expect(revoked.refreshTokenHash === before.refreshTokenHash).toBe(true);
    await me(issued.accessToken).expect(401);
    await refresh(issued.refreshToken).expect(401);
    await logout(issued.accessToken).expect(401);
    await expectSameSession(revoked);
  });

  it('logout rejects an expired access JWT and does not revoke its session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const expired = jwt.sign({ sub: user.id, sid: issued.sessionId }, { expiresIn: -60 });

    await logout(expired).expect(401);
    await expectSameSession(before);
  });

  it('refresh after logout cannot rotate the revoked session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    await logout(issued.accessToken).expect(200);
    const revoked = await session(issued.sessionId);

    await refresh(issued.refreshToken).expect(401);
    await expectSameSession(revoked);
  });

  it('logout after refresh revokes the replacement access and refresh tokens', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const { body } = await refresh(issued.refreshToken).expect(200);
    await logout(body.accessToken).expect(200);

    const revoked = await session(issued.sessionId);
    expect(revoked.revokedAt).toBeInstanceOf(Date);
    await me(body.accessToken).expect(401);
    await refresh(body.refreshToken).expect(401);
    await expectSameSession(revoked);
  });

  it('overlapping refresh and logout requests end with a revoked session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const [rotation, revocation] = await Promise.all([
      refresh(issued.refreshToken),
      logout(issued.accessToken),
    ]);

    expect(revocation.status).toBe(200);
    expect([200, 401]).toContain(rotation.status);
    const row = await session(issued.sessionId);
    expect(row.revokedAt).toBeInstanceOf(Date);

    if (rotation.status === 200) {
      expect(row.refreshTokenHash === refreshHash(rotation.body.refreshToken)).toBe(true);
      await me(rotation.body.accessToken).expect(401);
      await refresh(rotation.body.refreshToken).expect(401);
    } else {
      expect(row.refreshTokenHash === before.refreshTokenHash).toBe(true);
    }
    await me(issued.accessToken).expect(401);
    await refresh(issued.refreshToken).expect(401);
    await expectSameSession(row);
  });

  it('revocation commits before the queued refresh and preserves the session hash and expiry', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);

    const { firstResult: revoked, secondResult: rotation } = await finishFirstAuthRequest(
      '/auth/refresh',
      refresh(issued.refreshToken),
      async () => {
        await logout(issued.accessToken).expect(200);
        const row = await session(issued.sessionId);
        expect(row.revokedAt).toBeInstanceOf(Date);
        expect(row.refreshTokenHash === before.refreshTokenHash).toBe(true);
        expect(row.expiresAt).toEqual(before.expiresAt);
        expect(row.lastUsedAt).toEqual(before.lastUsedAt);
        return row;
      },
    );

    expect(rotation.status).toBe(401);
    expect(rotation.body.accessToken).toBeUndefined();
    expect(rotation.body.refreshToken).toBeUndefined();
    await me(issued.accessToken).expect(401);
    await expectSameSession(revoked);
  });

  it('rotation commits before the queued logout and its replacement tokens are revoked', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);

    const { firstResult: rotated, secondResult: revocation } = await finishFirstAuthRequest(
      '/auth/logout',
      logout(issued.accessToken),
      async () => {
        const { body } = await refresh(issued.refreshToken).expect(200);
        const row = await session(issued.sessionId);
        expect(row.revokedAt).toBeNull();
        expect(row.refreshTokenHash === before.refreshTokenHash).toBe(false);
        expect(row.refreshTokenHash === refreshHash(body.refreshToken)).toBe(true);
        expect(row.lastUsedAt).toBeInstanceOf(Date);
        return { row, body };
      },
    );

    expect(revocation.status).toBe(200);
    const revoked = await session(issued.sessionId);
    expect(revoked.revokedAt).toBeInstanceOf(Date);
    expect(revoked.refreshTokenHash === rotated.row.refreshTokenHash).toBe(true);
    expect(revoked.expiresAt).toEqual(rotated.row.expiresAt);
    expect(revoked.lastUsedAt).toEqual(rotated.row.lastUsedAt);
    await me(issued.accessToken).expect(401);
    await me(rotated.body.accessToken).expect(401);
    await refresh(issued.refreshToken).expect(401);
    await refresh(rotated.body.refreshToken).expect(401);
    await expectSameSession(revoked);
  });

  it('refresh rejects an account deactivated before the request', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    await db.update(users).set({ isActive: false }).where(eq(users.id, user.id));

    await refresh(issued.refreshToken).expect(401);
    await expectSameSession(before);
  });

  it('refresh waits for deactivation to commit and does not rotate the session', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const deactivation = await pool!.connect();
    let committed = false;
    let response: PromiseLike<{ status: number; body: Record<string, unknown> }> | undefined;

    try {
      const { rows: [{ pid }] } = await deactivation.query<{ pid: number }>(
        'select pg_backend_pid() as pid',
      );
      await deactivation.query('begin');
      await deactivation.query('update users set is_active = false where id = $1', [user.id]);

      response = refresh(issued.refreshToken).timeout({ deadline: 8_000 }).then((result) => result);
      await waitForRefreshLock(pid, 'user');
      await deactivation.query('commit');
      committed = true;

      const rejected = await response;
      expect(rejected.status).toBe(401);
      expect(rejected.body.accessToken).toBeUndefined();
      expect(rejected.body.refreshToken).toBeUndefined();
      await expectSameSession(before);
    } finally {
      try {
        if (!committed) await deactivation.query('rollback');
      } finally {
        deactivation.release();
        await Promise.resolve(response).catch(() => undefined);
      }
    }
  }, 10_000);

  it('refresh holds the account lock until rotation commits ahead of deactivation', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const deactivation = await pool!.connect();
    let signalSigning!: () => void;
    let releaseSigning!: () => void;
    const signing = new Promise<void>((resolve) => { signalSigning = resolve; });
    const canSign = new Promise<void>((resolve) => { releaseSigning = resolve; });
    const realSign = jwt.signAsync.bind(jwt);
    const signer = vi.spyOn(jwt, 'signAsync').mockImplementationOnce(async (payload, options) => {
      signalSigning();
      await canSign;
      return realSign(payload, options);
    });

    const rotation = refresh(issued.refreshToken).timeout({ deadline: 8_000 }).then((result) => result);
    let accountWrite: Promise<unknown> | undefined;
    try {
      await Promise.race([
        signing,
        rotation.then(() => { throw new Error('Refresh finished before the signing gate'); }),
      ]);

      const { rows: [{ pid }] } = await deactivation.query<{ pid: number }>(
        'select pg_backend_pid() as pid',
      );
      accountWrite = deactivation.query('update users set is_active = false where id = $1', [user.id]);
      await vi.waitFor(async () => {
        const { rows: [{ waiting }] } = await pool!.query<{ waiting: boolean }>(
          'select cardinality(pg_blocking_pids($1)) > 0 as waiting',
          [pid],
        );
        expect(waiting).toBe(true);
      }, { timeout: 2_500, interval: 20 });

      releaseSigning();
      const result = await rotation;
      expect(result.status).toBe(200);
      await accountWrite;

      const rotated = await session(issued.sessionId);
      expect(rotated.refreshTokenHash === refreshHash(result.body.refreshToken)).toBe(true);
      expect(rotated.lastUsedAt).toBeInstanceOf(Date);
      await me(result.body.accessToken).expect(401);
      await refresh(result.body.refreshToken).expect(401);
      await expectSameSession(rotated);
    } finally {
      releaseSigning();
      await rotation.catch(() => undefined);
      await accountWrite?.catch(() => undefined);
      signer.mockRestore();
      deactivation.release();
    }
  }, 10_000);

  it('refresh rejects a session that expires while waiting for its row lock', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    await db.update(authSessions).set({ expiresAt: new Date(Date.now() + 60_000) })
      .where(eq(authSessions.id, issued.sessionId));
    const before = await session(issued.sessionId);
    const lock = await pool!.connect();
    let committed = false;
    let response: PromiseLike<{ status: number; body: Record<string, unknown> }> | undefined;

    try {
      const { rows: [{ pid }] } = await lock.query<{ pid: number }>('select pg_backend_pid() as pid');
      await lock.query('begin');
      await lock.query('select id from auth_sessions where id = $1 for update', [issued.sessionId]);

      response = refresh(issued.refreshToken).timeout({ deadline: 8_000 }).then((result) => result);
      await waitForRefreshLock(pid, 'session');
      vi.useFakeTimers({ toFake: ['Date'] });
      vi.setSystemTime(before.expiresAt);

      await lock.query('commit');
      committed = true;

      const rejected = await response;
      expect(rejected.status).toBe(401);
      expect(rejected.body.accessToken).toBeUndefined();
      expect(rejected.body.refreshToken).toBeUndefined();
    } finally {
      try {
        if (!committed) await lock.query('rollback');
      } finally {
        lock.release();
        await Promise.resolve(response).catch(() => undefined);
        vi.useRealTimers();
      }
    }
    await expectSameSession(before);
  }, 10_000);

  it('refresh rolls back rotation if token signing fails', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const signer = vi.spyOn(jwt, 'signAsync').mockRejectedValueOnce(new Error('Synthetic signing failure'));

    try {
      const response = await refresh(issued.refreshToken).expect(500);
      expect(response.body.accessToken).toBeUndefined();
      expect(response.body.refreshToken).toBeUndefined();
      await expectSameSession(before);
    } finally {
      signer.mockRestore();
    }

    const retry = await refresh(issued.refreshToken).expect(200);
    expect((await session(issued.sessionId)).refreshTokenHash === refreshHash(retry.body.refreshToken)).toBe(true);
  });

  it('tokens from a completed refresh are rejected after account deactivation', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const { body } = await refresh(issued.refreshToken).expect(200);
    const before = await session(issued.sessionId);
    await db.update(users).set({ isActive: false }).where(eq(users.id, user.id));

    await me(body.accessToken).expect(401);
    await refresh(body.refreshToken).expect(401);
    await expectSameSession(before);
  });

  it('revoking one session leaves a second session for the same user active', async () => {
    const user = await seedUser();
    const first = await issue(user);
    const second = await issue(user);
    expect(first.sessionId === second.sessionId).toBe(false);
    expect(first.refreshToken === second.refreshToken).toBe(false);
    const otherBefore = await session(second.sessionId);

    await logout(first.accessToken).expect(200);
    await me(first.accessToken).expect(401);
    await refresh(first.refreshToken).expect(401);
    await me(second.accessToken).expect(200);
    await expectSameSession(otherBefore);
    const { body } = await refresh(second.refreshToken).expect(200);

    expect((await session(first.sessionId)).revokedAt).toBeInstanceOf(Date);
    expect((await session(second.sessionId)).revokedAt).toBeNull();
    expect((await session(second.sessionId)).refreshTokenHash === refreshHash(body.refreshToken)).toBe(true);
    expect(await sessionCount(user.id)).toBe(2);
  });

  it('a role promotion applies to an already issued access JWT', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const read = () => http.get('/ports').set('Authorization', 'Bearer ' + issued.accessToken);

    await read().expect(403);
    await db.update(users).set({ role: 'TECHNICIAN' }).where(eq(users.id, user.id));
    await read().expect(200);
    const { body } = await me(issued.accessToken).expect(200);

    expect(body.role).toBe('TECHNICIAN');
    await expectSameSession(before);
  });

  it('a role demotion removes access without reissuing the JWT', async () => {
    const user = await seedUser('ADMIN');
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const read = () => http.get('/ports').set('Authorization', 'Bearer ' + issued.accessToken);

    await read().expect(200);
    await db.update(users).set({ role: 'CUSTOMER' }).where(eq(users.id, user.id));
    await read().expect(403);
    const { body } = await me(issued.accessToken).expect(200);

    expect(body.role).toBe('CUSTOMER');
    await expectSameSession(before);
  });

  it('a method-level role policy overrides the controller role policy', async () => {
    const user = await seedUser('TECHNICIAN');
    const issued = await issue(user);
    const [station] = await db.insert(stations).values({
      stationCode: randomUUID(),
      name: 'Synthetic station',
      totalPorts: 1,
      status: 'ONLINE',
    }).returning();
    const [port] = await db.insert(ports).values({ stationId: station.id, portNumber: 1, status: 'EMPTY' }).returning();

    await http.get('/ports').set('Authorization', 'Bearer ' + issued.accessToken).expect(200);
    await http.patch('/ports/' + port.id + '/status')
      .set('Authorization', 'Bearer ' + issued.accessToken)
      .send({ status: 'DISABLED' })
      .expect(403);

    const [after] = await db.select().from(ports).where(eq(ports.id, port.id));
    expect(after).toEqual(port);
    expect(await db.$count(auditLogs, eq(auditLogs.entityId, port.id))).toBe(0);
  });

  it.each([
    ['missing', 'ADMIN', '/auth-security-fixture/no-policy'],
    ['missing', 'SUPER_ADMIN', '/auth-security-fixture/no-policy'],
    ['empty', 'ADMIN', '/auth-security-fixture/empty-policy'],
    ['empty', 'SUPER_ADMIN', '/auth-security-fixture/empty-policy'],
  ] as const)('%s role metadata fails closed for %s', async (_policy, role, route) => {
    const user = await seedUser(role);
    const issued = await issue(user);
    const before = await session(issued.sessionId);

    await http.get(route).set('Authorization', 'Bearer ' + issued.accessToken).expect(403);
    await expectSameSession(before);
  });

  it('SUPER_ADMIN can read an endpoint with a nonempty ADMIN-only policy', async () => {
    const user = await seedUser('SUPER_ADMIN');
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const count = await db.$count(auditLogs);

    await http.get('/audit-logs').set('Authorization', 'Bearer ' + issued.accessToken).expect(200);

    expect(await db.$count(auditLogs)).toBe(count);
    await expectSameSession(before);
  });

  it('login throttles the sixth request and admits valid credentials after the window', async () => {
    const user = await seedUser();
    for (let i = 0; i < 5; i++) {
      await login(user.email, 'synthetic-wrong-password').expect(401);
    }
    await login(user.email).expect(429);
    expect(await sessionCount(user.id)).toBe(0);

    vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 61_000);
    await login(user.email).expect(200);
    expect(await sessionCount(user.id)).toBe(1);
  });

  it('refresh throttles the eleventh request without consuming a valid token', async () => {
    const user = await seedUser();
    const issued = await issue(user);
    const before = await session(issued.sessionId);
    const unknown = randomBytes(48).toString('base64url');

    for (let i = 0; i < 10; i++) {
      await refresh(unknown).expect(401);
    }
    await refresh(issued.refreshToken).expect(429);
    await expectSameSession(before);

    vi.spyOn(Date, 'now').mockReturnValue(Date.now() + 61_000);
    const { body } = await refresh(issued.refreshToken).expect(200);
    expect((await session(issued.sessionId)).refreshTokenHash === refreshHash(body.refreshToken)).toBe(true);
    expect(await sessionCount(user.id)).toBe(1);
  });
});
