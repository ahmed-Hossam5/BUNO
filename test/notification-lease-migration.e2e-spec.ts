import { randomUUID } from 'node:crypto';
import { readMigrationFiles } from 'drizzle-orm/migrator';
import { drizzle } from 'drizzle-orm/node-postgres';
import { migrate } from 'drizzle-orm/node-postgres/migrator';
import { PgDialect } from 'drizzle-orm/pg-core';
import { Pool } from 'pg';

const databaseUrl = process.env.BUNO_TEST_DATABASE_URL;
const migrationConfig = { migrationsFolder: './drizzle' };

describe.skipIf(!databaseUrl)(
  'Notification counters migration (PostgreSQL)',
  () => {
    let catalog: Pool;
    let databaseName: string | undefined;
    let pool: Pool | undefined;

    beforeAll(() => {
      catalog = new Pool({ connectionString: databaseUrl });
    });

    beforeEach(async () => {
      const name = 'buno_test_' + randomUUID().replaceAll('-', '');
      await catalog.query('CREATE DATABASE ' + name);
      databaseName = name;
      const url = new URL(databaseUrl!);
      url.pathname = '/' + name;
      pool = new Pool({ connectionString: url.toString() });
    }, 15_000);

    afterEach(async () => {
      await pool?.end();
      if (databaseName) await catalog.query('DROP DATABASE ' + databaseName);
      pool = undefined;
      databaseName = undefined;
    }, 15_000);

    afterAll(async () => {
      await catalog?.end();
    });

    async function references() {
      const user = randomUUID();
      const device = randomUUID();
      const notification = randomUUID();
      await pool!.query(
        'INSERT INTO users (id, full_name, email, password_hash) VALUES ($1, $2, $3, $4)',
        [user, 'Migration fixture', user + '@example.invalid', 'fixture'],
      );
      await pool!.query(
        "INSERT INTO user_devices (id, user_id, installation_id, platform, fcm_token) VALUES ($1, $2, $3, 'ANDROID', $4)",
        [device, user, randomUUID(), 'fixture-' + device],
      );
      await pool!.query(
        "INSERT INTO notifications (id, user_id, type, title, message) VALUES ($1, $2, 'SYSTEM_ALERT', 'Fixture', 'Migration')",
        [notification, user],
      );
      return [notification, device];
    }

    it('replays the full history on an empty database and enforces the new counter defaults and ranges', async () => {
      await migrate(drizzle({ client: pool! }), migrationConfig);
      const {
        rows: [row],
      } = await pool!.query(
        'INSERT INTO notification_deliveries (notification_id, user_device_id) VALUES ($1, $2) RETURNING *',
        await references(),
      );
      expect(row).toMatchObject({
        status: 'PENDING',
        attempt_count: 0,
        lease_generation: '0',
        send_attempt_count: 0,
        max_attempts: 5,
        last_attempt_at: null,
      });
      await expect(
        pool!.query(
          'UPDATE notification_deliveries SET lease_generation = -1 WHERE id = $1',
          [row.id],
        ),
      ).rejects.toMatchObject({ code: '23514' });
      await expect(
        pool!.query(
          'UPDATE notification_deliveries SET send_attempt_count = -1 WHERE id = $1',
          [row.id],
        ),
      ).rejects.toMatchObject({ code: '23514' });
      await expect(
        pool!.query(
          'UPDATE notification_deliveries SET send_attempt_count = max_attempts + 1 WHERE id = $1',
          [row.id],
        ),
      ).rejects.toMatchObject({ code: '23514' });
    }, 30_000);

    it('preserves populated pending, processing and terminal rows and their historical retry budgets', async () => {
      const db = drizzle<Record<never, never>>({ client: pool! });
      const migrations = readMigrationFiles(migrationConfig);
      // Apply the recorded history through 0017 before inserting old-format rows.
      await new PgDialect().migrate(
        migrations.slice(0, 18),
        db._.session,
        migrationConfig,
      );
      const fixtures = [
        { status: 'PENDING', attempts: 0, maximum: 5, lockedUntil: null },
        { status: 'PENDING', attempts: 2, maximum: 5, lockedUntil: null },
        { status: 'PENDING', attempts: 5, maximum: 5, lockedUntil: null },
        {
          status: 'PROCESSING',
          attempts: 1,
          maximum: 4,
          lockedUntil: new Date(Date.now() + 120_000),
        },
        {
          status: 'PROCESSING',
          attempts: 3,
          maximum: 3,
          lockedUntil: new Date(Date.now() - 60_000),
        },
        { status: 'SENT', attempts: 1, maximum: 5, lockedUntil: null },
      ];
      for (const fixture of fixtures) {
        await pool!.query(
          `INSERT INTO notification_deliveries
           (notification_id, user_device_id, status, attempt_count, max_attempts,
            locked_until, last_attempt_at, last_error_code, sent_at)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)`,
          [
            ...(await references()),
            fixture.status,
            fixture.attempts,
            fixture.maximum,
            fixture.lockedUntil,
            fixture.attempts > 0 ? new Date() : null,
            fixture.status === 'PENDING' && fixture.attempts > 0
              ? 'messaging/internal-error'
              : null,
            fixture.status === 'SENT' ? new Date() : null,
          ],
        );
      }
      const readRows = async () =>
        (await pool!.query('SELECT * FROM notification_deliveries ORDER BY id'))
          .rows;
      const before = await readRows();
      await migrate(db, migrationConfig);
      await migrate(db, migrationConfig);
      const after = await readRows();
      expect(after).toEqual(
        before.map((row) => ({
          ...row,
          lease_generation: String(row.attempt_count),
          send_attempt_count: row.attempt_count,
        })),
      );
    }, 30_000);
  },
);
