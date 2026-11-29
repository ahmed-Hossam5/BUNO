import {
  type INestApplication,
  type LoggerService,
  ValidationPipe,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { drizzle } from 'drizzle-orm/node-postgres';
import { migrate } from 'drizzle-orm/node-postgres/migrator';
import { createHash, randomUUID } from 'node:crypto';
import { Pool } from 'pg';
import request from 'supertest';
import type { App } from 'supertest/types.js';

import { AppModule } from '../src/app.module.js';
import { DATABASE_CONNECTION } from '../src/database/database.constants.js';
import { DeviceCommandsService } from '../src/modules/device-commands/device-commands.service.js';
import { FIREBASE_MESSAGING } from '../src/modules/notifications/firebase/firebase-admin.provider.js';

type Role = 'CUSTOMER' | 'TECHNICIAN' | 'ADMIN' | 'SUPER_ADMIN';
type Station = { id: string; name: string; ports: { id: string }[] };

const databaseUrl = process.env.BUNO_TEST_DATABASE_URL;

// Requires a PostgreSQL role that can create a disposable database. The
// connection's existing database is used only to create/drop the random test DB.
describe.skipIf(!databaseUrl)('Phase 1 backend (PostgreSQL)', () => {
  let app: INestApplication<App> | undefined;
  let catalog: Pool | undefined;
  let pool: Pool;
  let createdDatabase = false;
  const databaseName = `buno_test_${randomUUID().replaceAll('-', '')}`;
  const tokens = new Map<Role, { token: string; userId: string }>();
  const logs: unknown[][] = [];
  const capture = (...args: unknown[]) => {
    logs.push(args);
  };
  const logger: LoggerService = {
    log: capture,
    error: capture,
    warn: capture,
    debug: capture,
    verbose: capture,
    fatal: capture,
  };
  const http = () => request(app!.getHttpServer());
  const bearer = (role: Role = 'ADMIN') => `Bearer ${tokens.get(role)!.token}`;

  beforeAll(async () => {
    catalog = new Pool({ connectionString: databaseUrl });
    await catalog.query(`CREATE DATABASE ${databaseName}`);
    createdDatabase = true;
    const isolatedUrl = new URL(databaseUrl!);
    isolatedUrl.pathname = `/${databaseName}`;
    pool = new Pool({ connectionString: isolatedUrl.toString() });
    const db = drizzle({ client: pool });
    await migrate(db, { migrationsFolder: './drizzle' });

    const module = await Test.createTestingModule({ imports: [AppModule] })
      .setLogger(logger)
      .overrideProvider(ConfigService)
      .useValue({ getOrThrow: () => randomSigningKey })
      .overrideProvider(DATABASE_CONNECTION)
      .useValue({ db, pool })
      .overrideProvider(FIREBASE_MESSAGING)
      .useValue({})
      .compile();
    app = module.createNestApplication();
    app.useGlobalPipes(
      new ValidationPipe({
        transform: true,
        whitelist: true,
        forbidNonWhitelisted: true,
      }),
    );
    await app.listen(0, '127.0.0.1');

    for (const role of [
      'CUSTOMER',
      'TECHNICIAN',
      'ADMIN',
      'SUPER_ADMIN',
    ] as const) {
      const { body } = await http()
        .post('/auth/register')
        .send({
          fullName: role,
          email: `${role.toLowerCase()}@example.invalid`,
          password: 'test-only-password',
        })
        .expect(201);
      await pool.query('UPDATE users SET role = $1 WHERE id = $2', [
        role,
        body.user.id,
      ]);
      tokens.set(role, { token: body.accessToken, userId: body.user.id });
    }
  }, 30_000);

  afterAll(async () => {
    try {
      if (app) await app.close();
      else await pool?.end();
    } finally {
      try {
        if (createdDatabase)
          await catalog!.query(`DROP DATABASE ${databaseName}`);
      } finally {
        await catalog?.end();
      }
    }
  }, 15_000);

  const randomSigningKey = randomUUID();

  async function createStation(totalPorts = 2): Promise<Station> {
    const { body } = await http()
      .post('/stations')
      .set('Authorization', bearer())
      .send({
        name: 'Inventory test station',
        stationCode: randomUUID(),
        totalPorts,
      })
      .expect(201);
    return body as Station;
  }

  async function registerBank(): Promise<string> {
    const { body } = await http()
      .post('/power-banks')
      .set('Authorization', bearer())
      .send({ deviceIdentifier: randomUUID() })
      .expect(201);
    return body.id as string;
  }

  async function openMaintenance(
    targetType: 'STATION' | 'PORT' | 'POWER_BANK',
    targetId: string,
  ): Promise<string> {
    const { body } = await http()
      .post('/maintenance')
      .set('Authorization', bearer())
      .send({
        targetType,
        targetId,
        maintenanceType: 'INSPECTION',
        title: 'Inventory inspection',
      })
      .expect(201);
    return body.id as string;
  }

  const changePort = (id: string, status: string) =>
    http()
      .patch(`/ports/${id}/status`)
      .set('Authorization', bearer())
      .send({ status });
  const place = (bankId: string, portId: string) =>
    http()
      .patch(`/power-banks/${bankId}/place`)
      .set('Authorization', bearer())
      .send({ portId });
  const relocate = (
    bankId: string,
    fromPortId: string | null,
    toPortId: string,
  ) =>
    http()
      .patch(`/power-banks/${bankId}/relocate`)
      .set('Authorization', bearer())
      .send({ fromPortId, toPortId });
  const start = (id: string) =>
    http().patch(`/maintenance/${id}/start`).set('Authorization', bearer());
  const complete = (id: string, options?: { returnPortId: string }) =>
    http()
      .patch(`/maintenance/${id}/complete`)
      .set('Authorization', bearer())
      .send({ resolutionNotes: 'Test result', ...options });
  const cancel = (id: string) =>
    http()
      .patch(`/maintenance/${id}/cancel`)
      .set('Authorization', bearer())
      .send({});

  async function onlineStation() {
    const station = await createStation();
    await pool.query("UPDATE stations SET status = 'ONLINE' WHERE id = $1", [
      station.id,
    ]);
    return station;
  }

  function queueCommand(
    stationId: string,
    commandType: string,
    portId?: string,
    role: Role = 'ADMIN',
  ) {
    return http()
      .post('/device-commands')
      .set('Authorization', bearer(role))
      .send({ stationId, commandType, portId });
  }

  async function stationKey(stationId: string): Promise<string> {
    const { body } = await http()
      .post('/stations/' + stationId + '/device-credential')
      .set('Authorization', bearer())
      .expect(201);
    return body.deviceKey;
  }

  it('limits staff command creation, listing, result reads and cancellation to administrators', async () => {
    const a = await onlineStation();
    const b = await onlineStation();
    const { body: command } = await queueCommand(
      a.id,
      'RESTART_STATION',
    ).expect(201);
    await queueCommand(
      b.id,
      'RESTART_STATION',
      undefined,
      'SUPER_ADMIN',
    ).expect(201);
    const path = '/device-commands/' + command.id;
    const endpoints = [
      () =>
        http()
          .post('/device-commands')
          .send({ stationId: b.id, commandType: 'RESTART_STATION' }),
      () => http().get('/device-commands').query({ stationId: b.id }),
      () => http().get(path),
      () => http().patch(path + '/cancel'),
    ];
    for (const endpoint of endpoints) {
      await endpoint().expect(401);
      await endpoint().set('Authorization', bearer('CUSTOMER')).expect(403);
      await endpoint().set('Authorization', bearer('TECHNICIAN')).expect(403);
    }
    const { body: list } = await http()
      .get('/device-commands')
      .query({ stationId: a.id })
      .set('Authorization', bearer())
      .expect(200);
    expect(list.data.map(({ id }: { id: string }) => id)).toEqual([command.id]);
    await http()
      .get(path)
      .set('Authorization', bearer('SUPER_ADMIN'))
      .expect(200);
    await http()
      .patch(path + '/cancel')
      .set('Authorization', bearer())
      .expect(200);

    // The service also rejects a caller that bypasses the controller guards.
    const commands = app!.get(DeviceCommandsService);
    const technician = {
      userId: tokens.get('TECHNICIAN')!.userId,
      role: 'TECHNICIAN' as const,
      ip: null,
    };
    await expect(
      commands.findAll({ page: 1, limit: 20 }, technician),
    ).rejects.toMatchObject({ status: 403 });
    await expect(
      commands.findOne(command.id, technician),
    ).rejects.toMatchObject({ status: 403 });
    await expect(commands.cancel(command.id, technician)).rejects.toMatchObject(
      { status: 403 },
    );
    await expect(
      commands.create(
        { stationId: b.id, commandType: 'RESTART_STATION' },
        technician,
      ),
    ).rejects.toMatchObject({ status: 403 });
    await expect(commands.poll(a.id, b.id)).rejects.toMatchObject({
      status: 403,
    });
  });

  it('binds device polling, acknowledgement and results to the authenticated station', async () => {
    const a = await onlineStation();
    const b = await onlineStation();
    const [keyA, keyB] = await Promise.all([
      stationKey(a.id),
      stationKey(b.id),
    ]);
    const { body: command } = await queueCommand(
      a.id,
      'LOCK_PORT',
      a.ports[0].id,
    ).expect(201);
    const pathA = '/device/stations/' + a.id + '/commands';
    const pathB = '/device/stations/' + b.id + '/commands';
    await http()
      .post(pathA + '/poll')
      .set('x-device-key', keyB)
      .expect(401);
    await http()
      .post(pathA + '/poll')
      .set('x-device-key', keyA)
      .expect(200);
    await http()
      .post(pathB + '/' + command.commandId + '/ack')
      .set('x-device-key', keyB)
      .expect(404);
    await http()
      .post(pathB + '/' + command.commandId + '/result')
      .set('x-device-key', keyB)
      .send({ success: true })
      .expect(404);
    await http()
      .post(pathA + '/' + command.commandId + '/result')
      .set('x-device-key', keyA)
      .send({ success: true })
      .expect(200);
  });

  it('rejects offline stations, cross-station ports and invalid command shapes', async () => {
    const offline = await createStation();
    const online = await onlineStation();
    await queueCommand(offline.id, 'UNLOCK_PORT', offline.ports[0].id).expect(
      409,
    );
    await queueCommand(offline.id, 'RESTART_STATION').expect(409);
    await queueCommand(online.id, 'LOCK_PORT', offline.ports[0].id).expect(404);
    await queueCommand(online.id, 'LOCK_PORT').expect(400);
    await queueCommand(online.id, 'RESTART_STATION', online.ports[0].id).expect(
      400,
    );
    await queueCommand(online.id, 'INVALID_COMMAND').expect(400);
  });

  it('rejects disabled ports and open or active maintenance on affected targets', async () => {
    const station = await onlineStation();
    const [disabled, held] = station.ports;
    await changePort(disabled.id, 'DISABLED').expect(200);
    await queueCommand(station.id, 'UNLOCK_PORT', disabled.id).expect(409);
    const portMaintenance = await openMaintenance('PORT', held.id);
    await queueCommand(station.id, 'UNLOCK_PORT', held.id).expect(409);
    await queueCommand(station.id, 'RESTART_STATION').expect(409);
    await start(portMaintenance).expect(200);
    await queueCommand(station.id, 'UNLOCK_PORT', held.id).expect(409);
    await complete(portMaintenance).expect(200);
    const stationMaintenance = await openMaintenance('STATION', station.id);
    await queueCommand(station.id, 'UNLOCK_PORT', held.id).expect(409);
    await start(stationMaintenance).expect(200);
    await queueCommand(station.id, 'RESTART_STATION').expect(409);
  });

  it('requires eligible inventory for release and rejects unverified charging state', async () => {
    const station = await onlineStation();
    const [port] = station.ports;
    await queueCommand(station.id, 'RELEASE_POWER_BANK', port.id).expect(409);
    const bank = await registerBank();
    await place(bank, port.id).expect(200);
    for (const type of ['LOCK_PORT', 'UNLOCK_PORT', 'STOP_CHARGING']) {
      await queueCommand(station.id, type, port.id).expect(409);
    }
    const {
      rows: [rental],
    } = await pool.query(
      'INSERT INTO rentals (user_id, power_bank_id, pickup_station_id, pickup_port_id) VALUES ($1, $2, $3, $4) RETURNING id',
      [tokens.get('CUSTOMER')!.userId, bank, station.id, port.id],
    );
    await queueCommand(station.id, 'RELEASE_POWER_BANK', port.id).expect(409);
    await queueCommand(station.id, 'RESTART_STATION').expect(409);
    await pool.query("UPDATE rentals SET status = 'CANCELLED' WHERE id = $1", [
      rental.id,
    ]);
    const record = await openMaintenance('POWER_BANK', bank);
    await queueCommand(station.id, 'RELEASE_POWER_BANK', port.id).expect(409);
    await cancel(record).expect(200);
    const { body: released } = await queueCommand(
      station.id,
      'RELEASE_POWER_BANK',
      port.id,
    ).expect(201);
    expect(released.powerBankId).toBe(bank);
  });

  it('serializes same-port commands, station restarts and competing inventory changes', async () => {
    const station = await onlineStation();
    const [first, second] = station.ports;
    const samePort = await Promise.all([
      queueCommand(station.id, 'LOCK_PORT', first.id),
      queueCommand(station.id, 'UNLOCK_PORT', first.id),
    ]);
    expect(samePort.map(({ status }) => status).sort()).toEqual([201, 409]);
    await queueCommand(station.id, 'RESTART_STATION').expect(409);
    const winner = samePort.find(({ status }) => status === 201)!;
    await http()
      .patch('/device-commands/' + winner.body.id + '/cancel')
      .set('Authorization', bearer())
      .expect(200);
    const stationRace = await Promise.all([
      queueCommand(station.id, 'RESTART_STATION'),
      queueCommand(station.id, 'UNLOCK_PORT', first.id),
    ]);
    expect(stationRace.map(({ status }) => status).sort()).toEqual([201, 409]);
    const active = stationRace.find(({ status }) => status === 201)!;
    await http()
      .patch('/device-commands/' + active.body.id + '/cancel')
      .set('Authorization', bearer())
      .expect(200);
    const inventoryRace = await Promise.all([
      changePort(second.id, 'DISABLED'),
      queueCommand(station.id, 'UNLOCK_PORT', second.id),
    ]);
    expect(inventoryRace.filter(({ status }) => status === 409)).toHaveLength(
      1,
    );
    expect([200, 201]).toContain(
      inventoryRace.find(({ status }) => status !== 409)?.status,
    );
  });

  it('revalidates queued commands and retransmissions before delivering them', async () => {
    const station = await onlineStation();
    const [port] = station.ports;
    const key = await stationKey(station.id);
    const { body: command } = await queueCommand(
      station.id,
      'UNLOCK_PORT',
      port.id,
    ).expect(201);
    const path = '/device/stations/' + station.id + '/commands';
    const poll = () =>
      http()
        .post(path + '/poll')
        .set('x-device-key', key)
        .expect(200);
    const record = await openMaintenance('PORT', port.id);
    expect((await poll()).body.commands).toEqual([]);
    const get = () =>
      http()
        .get('/device-commands/' + command.id)
        .set('Authorization', bearer())
        .expect(200);
    expect((await get()).body.status).toBe('PENDING');
    await cancel(record).expect(200);
    expect((await poll()).body.commands[0].commandId).toBe(command.commandId);
    const nextRecord = await openMaintenance('PORT', port.id);
    expect((await poll()).body.commands).toEqual([]);
    expect((await get()).body.status).toBe('SENT');
    await cancel(nextRecord).expect(200);
    await http()
      .post(path + '/' + command.commandId + '/result')
      .set('x-device-key', key)
      .send({ success: true })
      .expect(200);
  });

  async function portState(portId: string) {
    const { rows } = await pool.query<{
      status: string;
      bank_id: string | null;
    }>(
      'SELECT p.status, b.id AS bank_id FROM ports p LEFT JOIN power_banks b ON b.current_port_id = p.id WHERE p.id = $1',
      [portId],
    );
    return rows[0];
  }

  it('requires admin role for every inventory write and credential mutation', async () => {
    const fixtureId = randomUUID();
    const writes = [
      () => http().post('/stations'),
      () => http().patch(`/stations/${fixtureId}`),
      () => http().patch(`/ports/${fixtureId}/status`),
      () => http().post('/power-banks'),
      () => http().patch(`/power-banks/${fixtureId}/place`),
      () => http().patch(`/power-banks/${fixtureId}/relocate`),
      () => http().post(`/stations/${fixtureId}/device-credential`),
      () => http().delete(`/stations/${fixtureId}/device-credential`),
    ];
    for (const write of writes) {
      await write().expect(401);
      await write().set('Authorization', 'Bearer invalid').expect(401);
      await write().set('Authorization', bearer('CUSTOMER')).expect(403);
      await write().set('Authorization', bearer('TECHNICIAN')).expect(403);
    }
    const station = await createStation();
    await http()
      .patch(`/stations/${station.id}`)
      .set('Authorization', bearer('SUPER_ADMIN'))
      .send({ name: '  Updated by super admin  ' })
      .expect(200);
    await http()
      .get(`/stations/${station.id}`)
      .expect(200)
      .expect(({ body }) => {
        expect(body.name).toBe('Updated by super admin');
      });
  });

  it('publishes only the discovery projection and keeps inventory reads staff-only', async () => {
    const station = await createStation();
    const bankId = await registerBank();
    await http()
      .get(`/stations/${station.id}`)
      .expect(200)
      .expect(({ body }) => {
        expect(Object.keys(body).sort()).toEqual(['id', 'name', 'status']);
      });
    await http()
      .get('/stations')
      .expect(200)
      .expect(({ body }) => {
        expect(Object.keys(body.data[0]).sort()).toEqual([
          'id',
          'name',
          'status',
        ]);
      });
    const reads = [
      '/ports',
      `/ports/${station.ports[0].id}`,
      `/stations/${station.id}/ports`,
      '/power-banks',
      `/power-banks/${bankId}`,
      `/power-banks/${bankId}/movements`,
      `/stations/${station.id}/power-banks`,
    ];
    for (const url of reads) {
      await http().get(url).expect(401);
      await http()
        .get(url)
        .set('Authorization', bearer('CUSTOMER'))
        .expect(403);
      await http()
        .get(url)
        .set('Authorization', bearer('TECHNICIAN'))
        .expect(200);
    }
  });

  it('issues, rotates and revokes station credentials without storing or logging plaintext', async () => {
    const a = await createStation();
    const b = await createStation();
    const resource = `/stations/${a.id}/device-credential`;
    const poll = (stationId: string, key: string) =>
      http()
        .post(`/device/stations/${stationId}/commands/poll`)
        .set('x-device-key', key);
    await poll(a.id, 'A'.repeat(43)).expect(401);
    const first = await http()
      .post(resource)
      .set('Authorization', bearer())
      .expect(201)
      .expect('Cache-Control', 'no-store');
    expect(Object.keys(first.body).sort()).toEqual([
      'deviceKey',
      'issuedAt',
      'stationId',
    ]);
    const key = first.body.deviceKey as string;
    await poll(a.id, key).expect(200);
    await poll(b.id, key).expect(401);
    await poll(a.id, 'A'.repeat(43)).expect(401);

    await pool.query("UPDATE stations SET status = 'ONLINE' WHERE id = $1", [
      a.id,
    ]);
    const command = await http()
      .post('/device-commands')
      .set('Authorization', bearer())
      .send({ stationId: a.id, commandType: 'RESTART_STATION' })
      .expect(201);
    await poll(a.id, key).expect(200);
    const commandPath = `/device/stations/${a.id}/commands/${command.body.commandId}`;
    await http()
      .post(`${commandPath}/ack`)
      .set('x-device-key', key)
      .expect(200);
    await http()
      .post(`${commandPath}/result`)
      .set('x-device-key', key)
      .send({ success: true })
      .expect(200);

    const persisted = await pool.query(
      'SELECT * FROM station_device_credentials WHERE station_id = $1',
      [a.id],
    );
    expect(
      persisted.rows[0].key_hash ===
        createHash('sha256').update(key).digest('hex'),
    ).toBe(true);
    expect(persisted.rows[0].last_used_at).toBeInstanceOf(Date);
    expect(JSON.stringify(persisted.rows).includes(key)).toBe(false);

    const rotated = await http()
      .post(resource)
      .set('Authorization', bearer())
      .expect(201);
    const nextKey = rotated.body.deviceKey as string;
    expect(key === nextKey).toBe(false);
    await poll(a.id, key).expect(401);
    await poll(a.id, nextKey).expect(200);
    await http()
      .delete(resource)
      .set('Authorization', bearer('SUPER_ADMIN'))
      .expect(204);
    await http().delete(resource).set('Authorization', bearer()).expect(204);
    await poll(a.id, nextKey).expect(401);
    const audit = await pool.query(
      'SELECT * FROM audit_logs WHERE entity_id = $1 AND entity_type = $2',
      [a.id, 'station_device_credential'],
    );
    expect(audit.rowCount).toBe(3);
    const messages = JSON.stringify({ audit: audit.rows, logs });
    for (const secret of [
      key,
      nextKey,
      createHash('sha256').update(key).digest('hex'),
    ]) {
      expect(messages.includes(secret)).toBe(false);
    }
  });

  it.each([
    ['EMPTY', 'complete'],
    ['DISABLED', 'complete'],
    ['DISABLED', 'cancel'],
  ] as const)(
    'restores %s port after maintenance %s',
    async (status, transition) => {
      const {
        ports: [port],
      } = await createStation();
      if (status === 'DISABLED') await changePort(port.id, status).expect(200);
      const id = await openMaintenance('PORT', port.id);
      await changePort(port.id, status).expect(409);
      await start(id).expect(200);
      expect(await portState(port.id)).toEqual({
        status: 'MAINTENANCE',
        bank_id: null,
      });
      await changePort(port.id, 'EMPTY').expect(409);
      await (transition === 'cancel' ? cancel(id) : complete(id)).expect(200);
      expect(await portState(port.id)).toEqual({ status, bank_id: null });
    },
  );

  it('preserves assigned technicians’ maintenance permissions without granting inventory writes', async () => {
    const {
      ports: [port],
    } = await createStation();
    const id = await openMaintenance('PORT', port.id);
    const assign = (role: Role) =>
      http()
        .patch(`/maintenance/${id}/assign`)
        .set('Authorization', bearer())
        .send({ assignedTo: tokens.get(role)!.userId });
    const startAsTechnician = () =>
      http()
        .patch(`/maintenance/${id}/start`)
        .set('Authorization', bearer('TECHNICIAN'));
    await assign('ADMIN').expect(200);
    await startAsTechnician().expect(403);
    await assign('TECHNICIAN').expect(200);
    await http()
      .patch(`/ports/${port.id}/status`)
      .set('Authorization', bearer('TECHNICIAN'))
      .send({ status: 'DISABLED' })
      .expect(403);
    await startAsTechnician().expect(200);
    await http()
      .patch(`/maintenance/${id}/complete`)
      .set('Authorization', bearer('TECHNICIAN'))
      .send({ resolutionNotes: 'Assigned inspection completed' })
      .expect(200);
  });

  it.each([null, 'OCCUPIED', 'MAINTENANCE'])(
    'rejects unsafe legacy previous state %s',
    async (state) => {
      const {
        ports: [port],
      } = await createStation();
      const id = await openMaintenance('PORT', port.id);
      await start(id).expect(200);
      await pool.query(
        'UPDATE maintenance_records SET previous_status = $1 WHERE id = $2',
        [state, id],
      );
      await complete(id).expect(409);
      await cancel(id).expect(409);
      const { rows } = await pool.query(
        'SELECT status FROM maintenance_records WHERE id = $1',
        [id],
      );
      expect(rows[0].status).toBe('IN_PROGRESS');
      expect(await portState(port.id)).toEqual({
        status: 'MAINTENANCE',
        bank_id: null,
      });
    },
  );

  it('rejects restoration when a bank assignment contradicts the recorded previous status', async () => {
    const {
      ports: [port],
    } = await createStation();
    const bankId = await registerBank();
    const id = await openMaintenance('PORT', port.id);
    await start(id).expect(200);
    await pool.query(
      'UPDATE power_banks SET current_port_id = $1 WHERE id = $2',
      [port.id, bankId],
    );
    await complete(id).expect(409);
    expect(await portState(port.id)).toEqual({
      status: 'MAINTENANCE',
      bank_id: bankId,
    });
  });

  it('blocks inventory at a station in maintenance and serializes station and port maintenance', async () => {
    const station = await createStation();
    const [port, other] = station.ports;
    const stationWork = await openMaintenance('STATION', station.id);
    const portWork = await openMaintenance('PORT', port.id);
    const transitions = await Promise.all([
      start(stationWork),
      start(portWork),
    ]);
    expect(transitions.map(({ status }) => status).sort()).toEqual([200, 409]);
    if (transitions[1].status === 200) {
      await complete(portWork).expect(200);
      await start(stationWork).expect(200);
    }
    const bankId = await registerBank();
    await place(bankId, other.id).expect(409);
    await changePort(other.id, 'DISABLED').expect(409);
    expect(await portState(other.id)).toEqual({
      status: 'EMPTY',
      bank_id: null,
    });
    await complete(stationWork).expect(200);
    await place(bankId, other.id).expect(200);
  });

  it('moves a docked bank atomically and keeps movement history and actor details', async () => {
    const source = await createStation();
    const destination = await createStation();
    const from = source.ports[0].id;
    const to = destination.ports[0].id;
    const bankId = await registerBank();
    await place(bankId, from).expect(200);
    await relocate(bankId, null, to).expect(409);
    await changePort(to, 'DISABLED').expect(200);
    await relocate(bankId, from, to).expect(409);
    await changePort(to, 'EMPTY').expect(200);
    const { body } = await relocate(bankId, from, to).expect(200);
    expect(body.movement).toMatchObject({
      fromStationId: source.id,
      fromPortId: from,
      toStationId: destination.id,
      toPortId: to,
      movementType: 'RELOCATION',
      performedBy: tokens.get('ADMIN')!.userId,
    });
    expect(await portState(from)).toEqual({ status: 'EMPTY', bank_id: null });
    expect(await portState(to)).toEqual({
      status: 'OCCUPIED',
      bank_id: bankId,
    });
    await place(bankId, from).expect(409);
    await changePort(to, 'EMPTY').expect(409);
    await changePort(to, 'OCCUPIED').expect(400);
  });

  it('rejects relocation when a rental or transfer reserves the bank or destination', async () => {
    const source = await createStation();
    const destination = await createStation();
    const from = source.ports[0].id;
    const to = destination.ports[0].id;
    const bankId = await registerBank();
    const reservedBankId = await registerBank();
    await place(bankId, from).expect(200);
    const {
      rows: [rental],
    } = await pool.query(
      'INSERT INTO rentals (user_id, power_bank_id, pickup_station_id, pickup_port_id) VALUES ($1, $2, $3, $4) RETURNING id',
      [tokens.get('CUSTOMER')!.userId, bankId, source.id, from],
    );
    await relocate(bankId, from, to).expect(409);
    await pool.query("UPDATE rentals SET status = 'CANCELLED' WHERE id = $1", [
      rental.id,
    ]);

    const {
      rows: [mission],
    } = await pool.query(
      'INSERT INTO transfer_missions (source_station_id, destination_station_id, created_by) VALUES ($1, $2, $3) RETURNING id',
      [source.id, destination.id, tokens.get('ADMIN')!.userId],
    );
    const {
      rows: [item],
    } = await pool.query(
      'INSERT INTO transfer_mission_items (mission_id, power_bank_id, from_station_id, from_port_id, to_station_id, to_port_id) VALUES ($1, $2, $3, $4, $5, $6) RETURNING id',
      [
        mission.id,
        reservedBankId,
        source.id,
        source.ports[1].id,
        destination.id,
        to,
      ],
    );
    await relocate(bankId, from, to).expect(409);
    expect(await portState(from)).toEqual({
      status: 'OCCUPIED',
      bank_id: bankId,
    });
    expect(await portState(to)).toEqual({ status: 'EMPTY', bank_id: null });
    await pool.query(
      "UPDATE transfer_mission_items SET status = 'CANCELLED' WHERE id = $1",
      [item.id],
    );
    await relocate(bankId, from, to).expect(200);
  });

  it.each(['complete', 'cancel'] as const)(
    'leaves bank maintenance %s without a return port undocked',
    async (transition) => {
      const {
        ports: [source, destination],
      } = await createStation();
      const bankId = await registerBank();
      await place(bankId, source.id).expect(200);
      const id = await openMaintenance('POWER_BANK', bankId);
      await relocate(bankId, source.id, destination.id).expect(409);
      await start(id).expect(200);
      await (transition === 'cancel' ? cancel(id) : complete(id)).expect(200);
      const { rows } = await pool.query(
        'SELECT status, current_port_id FROM power_banks WHERE id = $1',
        [bankId],
      );
      expect(rows[0]).toEqual({ status: 'AVAILABLE', current_port_id: null });
      expect(await portState(source.id)).toEqual({
        status: 'EMPTY',
        bank_id: null,
      });
      await place(bankId, destination.id).expect(409);
      await relocate(bankId, null, destination.id).expect(200);
      expect(await portState(destination.id)).toEqual({
        status: 'OCCUPIED',
        bank_id: bankId,
      });
    },
  );

  it('blocks maintenance returns and placements into a port with an open record', async () => {
    const {
      ports: [source, destination],
    } = await createStation();
    const bankId = await registerBank();
    const otherBankId = await registerBank();
    await place(bankId, source.id).expect(200);
    const portWork = await openMaintenance('PORT', destination.id);
    await place(otherBankId, destination.id).expect(409);
    await relocate(bankId, source.id, destination.id).expect(409);
    const bankWork = await openMaintenance('POWER_BANK', bankId);
    await start(bankWork).expect(200);
    await complete(bankWork, { returnPortId: destination.id }).expect(409);
    await cancel(portWork).expect(200);
    await complete(bankWork, { returnPortId: destination.id }).expect(200);
    expect(await portState(destination.id)).toEqual({
      status: 'OCCUPIED',
      bank_id: bankId,
    });
  });

  it('allows only one concurrent move into a port and only one simultaneous move of a bank', async () => {
    const {
      ports: [a, b, c, d],
    } = await createStation(4);
    const bankA = await registerBank();
    const bankB = await registerBank();
    await place(bankA, a.id).expect(200);
    await place(bankB, b.id).expect(200);

    const moves = await Promise.all([
      relocate(bankA, a.id, c.id),
      relocate(bankB, b.id, c.id),
    ]);
    expect(moves.map(({ status }) => status).sort()).toEqual([200, 409]);
    const winner = moves[0].status === 200 ? bankA : bankB;
    const unusedSource = winner === bankA ? a : b;
    expect(await portState(c.id)).toEqual({
      status: 'OCCUPIED',
      bank_id: winner,
    });
    expect(await portState(unusedSource.id)).toEqual({
      status: 'EMPTY',
      bank_id: null,
    });

    const sameBank = await Promise.all([
      relocate(winner, c.id, unusedSource.id),
      relocate(winner, c.id, d.id),
    ]);
    expect(sameBank.map(({ status }) => status).sort()).toEqual([200, 409]);
    expect(await portState(c.id)).toEqual({ status: 'EMPTY', bank_id: null });
    const finalPorts = await Promise.all([
      portState(unusedSource.id),
      portState(d.id),
    ]);
    expect(finalPorts.filter(({ bank_id }) => bank_id === winner)).toHaveLength(
      1,
    );
  });

  it('records inventory create, update, status and movement audit rows with actor and IP', async () => {
    const station = await createStation();
    const [source, destination] = station.ports;
    await http()
      .patch(`/stations/${station.id}`)
      .set('Authorization', bearer())
      .send({ stationCode: ' ' })
      .expect(400);
    await http()
      .patch(`/stations/${station.id}`)
      .set('Authorization', bearer())
      .send({ name: '  Updated station  ' })
      .expect(200);
    await changePort(source.id, 'DISABLED').expect(200);
    await changePort(source.id, 'EMPTY').expect(200);
    const bankId = await registerBank();
    await place(bankId, source.id).expect(200);
    await relocate(bankId, source.id, destination.id).expect(200);
    const { rows } = await pool.query(
      'SELECT * FROM audit_logs WHERE entity_id = ANY($1) ORDER BY created_at',
      [[station.id, source.id, bankId]],
    );
    expect(rows).toHaveLength(7);
    for (const row of rows) {
      expect(row.user_id).toBe(tokens.get('ADMIN')!.userId);
      expect(row.created_at).toBeInstanceOf(Date);
      expect(row.ip_address).toBeTruthy();
    }
    expect(rows).toEqual(
      expect.arrayContaining([
        expect.objectContaining({
          entity_type: 'station',
          action: 'UPDATE',
          old_values: { name: station.name, stationCode: expect.any(String) },
          new_values: {
            name: 'Updated station',
            stationCode: expect.any(String),
          },
        }),
        expect.objectContaining({
          entity_type: 'port',
          action: 'STATUS_CHANGE',
          old_values: { status: 'EMPTY' },
          new_values: { status: 'DISABLED' },
        }),
        expect.objectContaining({
          entity_type: 'power_bank',
          action: 'UPDATE',
          old_values: expect.objectContaining({ currentPortId: null }),
          new_values: expect.objectContaining({
            movementType: 'INITIAL_PLACEMENT',
          }),
        }),
        expect.objectContaining({
          entity_type: 'power_bank',
          action: 'UPDATE',
          old_values: expect.objectContaining({ currentPortId: source.id }),
          new_values: expect.objectContaining({ movementType: 'RELOCATION' }),
        }),
      ]),
    );
  });
});
