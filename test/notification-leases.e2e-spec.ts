import { randomUUID } from 'node:crypto';
import { setImmediate } from 'node:timers/promises';
import { drizzle } from 'drizzle-orm/node-postgres';
import { migrate } from 'drizzle-orm/node-postgres/migrator';
import { Pool } from 'pg';
import type {
  DevicePushResult,
  FirebaseMessagingService,
} from '../src/modules/notifications/firebase/firebase-messaging.service.js';
import { NotificationsService } from '../src/modules/notifications/notifications.service.js';

const databaseUrl = process.env.BUNO_TEST_DATABASE_URL;

describe.skipIf(!databaseUrl)('Notification lease fencing (PostgreSQL)', () => {
  const databaseName = 'buno_test_' + randomUUID().replaceAll('-', '');
  let catalog: Pool | undefined;
  let pool: Pool;
  let created = false;

  beforeAll(async () => {
    catalog = new Pool({ connectionString: databaseUrl });
    await catalog.query('CREATE DATABASE ' + databaseName);
    created = true;
    const url = new URL(databaseUrl!);
    url.pathname = '/' + databaseName;
    pool = new Pool({ connectionString: url.toString() });
    await migrate(drizzle({ client: pool }), { migrationsFolder: './drizzle' });
  }, 30_000);

  beforeEach(async () => {
    await pool.query('DELETE FROM notifications');
  });

  afterAll(async () => {
    try {
      await pool?.end();
      if (created) await catalog!.query('DROP DATABASE ' + databaseName);
    } finally {
      await catalog?.end();
    }
  }, 15_000);

  function worker(sendToDevice: FirebaseMessagingService['sendToDevice']) {
    return new NotificationsService({ db: drizzle({ client: pool }), pool }, {
      sendToDevice,
    } as FirebaseMessagingService);
  }

  const success = (deviceId: string): DevicePushResult => ({
    deviceId,
    success: true,
    invalidToken: false,
  });

  async function seed(maxAttempts = 5) {
    const user = randomUUID();
    const device = randomUUID();
    await pool.query(
      'INSERT INTO users (id, full_name, email, password_hash) VALUES ($1, $2, $3, $4)',
      [user, 'Notification fixture', user + '@example.invalid', 'fixture'],
    );
    await pool.query(
      "INSERT INTO user_devices (id, user_id, installation_id, platform, fcm_token) VALUES ($1, $2, $3, 'ANDROID', $4)",
      [device, user, randomUUID(), 'fixture-' + device],
    );
    const created = await worker(async ({ deviceId }) =>
      success(deviceId),
    ).createForUser({
      userId: user,
      type: 'SYSTEM_ALERT',
      title: 'Fixture',
      message: 'Test',
    });
    expect(created.deliveriesCreated).toBe(1);
    const {
      rows: [row],
    } = await pool.query<{ id: string }>(
      'UPDATE notification_deliveries SET max_attempts = $2 WHERE notification_id = $1 RETURNING id',
      [created.notification.id, maxAttempts],
    );
    return { id: row.id, device, user, notification: created.notification.id };
  }

  async function expire(id: string) {
    await pool.query(
      "UPDATE notification_deliveries SET locked_until = clock_timestamp() - interval '1 second' WHERE id = $1",
      [id],
    );
  }

  async function delivery(id: string) {
    const {
      rows: [row],
    } = await pool.query(
      'SELECT *, next_attempt_at > clock_timestamp() AS retry_in_future FROM notification_deliveries WHERE id = $1',
      [id],
    );
    return row;
  }

  it('advances only the generation on claim and reclaim and renews the current lease when reserving a send', async () => {
    const { id } = await seed();
    const send = vi.fn(async ({ deviceId }: { deviceId: string }) => {
      const row = await delivery(id);
      expect(row).toMatchObject({
        status: 'PROCESSING',
        lease_generation: '2',
        send_attempt_count: 1,
        attempt_count: 0,
        last_attempt_at: expect.any(Date),
      });
      expect(
        row.locked_until.getTime() - row.last_attempt_at.getTime(),
      ).toBeGreaterThan(119_000);
      return success(deviceId);
    });
    const first = worker(send);
    const second = worker(send);
    const results = await Promise.all([
      first['claimPendingDeliveries'](1),
      second['claimPendingDeliveries'](1),
    ]);
    expect(results.map((rows) => rows.length).sort()).toEqual([0, 1]);
    const [previous] = results.flat();
    expect(previous).toMatchObject({
      leaseGeneration: 1n,
      sendAttemptCount: 0,
    });
    expect(await delivery(id)).toMatchObject({
      lease_generation: '1',
      send_attempt_count: 0,
      last_attempt_at: null,
    });
    expect(await second['claimPendingDeliveries'](1)).toEqual([]);
    await expire(id);
    expect(await first['deliverOne'](previous)).toBe('CLAIM_LOST');
    const [current] = await second['claimPendingDeliveries'](1);
    expect(current).toMatchObject({ leaseGeneration: 2n, sendAttemptCount: 0 });
    const claimed = await delivery(id);
    expect(await first['deliverOne'](previous)).toBe('CLAIM_LOST');
    expect(await delivery(id)).toEqual(claimed);
    expect(send).not.toHaveBeenCalled();
    await pool.query(
      "UPDATE notification_deliveries SET locked_until = clock_timestamp() + interval '10 seconds' WHERE id = $1",
      [id],
    );
    const outcomes = await Promise.all([
      second['deliverOne'](current),
      second['deliverOne'](current),
    ]);
    expect(outcomes.sort()).toEqual(['CLAIM_LOST', 'SENT']);
    expect(send).toHaveBeenCalledOnce();
    expect(await delivery(id)).toMatchObject({
      status: 'SENT',
      lease_generation: '2',
      send_attempt_count: 1,
      locked_until: null,
    });
    expect(await second['reserveSendAttempt'](current)).toBeUndefined();
  });

  it('reclaims repeated abandoned claims without spending the final send attempt', async () => {
    const { id } = await seed(1);
    const send = vi.fn(async ({ deviceId }: { deviceId: string }) =>
      success(deviceId),
    );
    const service = worker(send);
    const abandoned = [];
    for (let generation = 1n; generation <= 6n; generation++) {
      const [claim] = await service['claimPendingDeliveries'](1);
      expect(claim).toMatchObject({
        leaseGeneration: generation,
        sendAttemptCount: 0,
      });
      abandoned.push(claim);
      await expire(id);
    }
    const [current] = await service['claimPendingDeliveries'](1);
    expect(current).toMatchObject({ leaseGeneration: 7n, sendAttemptCount: 0 });
    const claimed = await delivery(id);
    for (const claim of abandoned) {
      expect(await service['reserveSendAttempt'](claim)).toBeUndefined();
    }
    expect(await delivery(id)).toEqual(claimed);
    expect(send).not.toHaveBeenCalled();
    expect(await service['deliverOne'](current)).toBe('SENT');
    expect(send).toHaveBeenCalledOnce();
    expect(await delivery(id)).toMatchObject({
      status: 'SENT',
      lease_generation: '7',
      send_attempt_count: 1,
    });
  });

  it.each(['success', 'invalid-token', 'transient'] as const)(
    'fences a late %s from an expired worker that already started sending',
    async (outcome) => {
      const { id, device } = await seed();
      let started!: () => void;
      const ready = new Promise<void>((resolve) => {
        started = resolve;
      });
      let finish!: (result: DevicePushResult) => void;
      const pending = new Promise<DevicePushResult>((resolve) => {
        finish = resolve;
      });
      const old = worker(() => {
        started();
        return pending;
      });
      const current = worker(async ({ deviceId }) => success(deviceId));
      const job = old.processPendingDeliveries(1);
      try {
        await Promise.race([
          ready,
          job.then(() => {
            throw new Error('Old worker did not start sending');
          }),
        ]);
        await expire(id);
        const [claim] = await current['claimPendingDeliveries'](1);
        expect(claim).toMatchObject({
          leaseGeneration: 2n,
          sendAttemptCount: 1,
        });
        // Alternate between a still-active replacement and a completed one.
        if (outcome === 'success')
          expect(await current['deliverOne'](claim)).toBe('SENT');
        finish({
          deviceId: device,
          success: outcome === 'success',
          invalidToken: outcome === 'invalid-token',
          errorCode:
            outcome === 'invalid-token'
              ? 'messaging/registration-token-not-registered'
              : 'messaging/internal-error',
        });
        expect(await job).toMatchObject({
          claimed: 1,
          claimLost: 1,
          sent: 0,
          failed: 0,
          retryScheduled: 0,
        });
        expect(await delivery(id)).toMatchObject({
          status: outcome === 'success' ? 'SENT' : 'PROCESSING',
          lease_generation: '2',
          send_attempt_count: outcome === 'success' ? 2 : 1,
          failed_at: null,
          last_error_code: null,
        });
        const {
          rows: [registration],
        } = await pool.query(
          'SELECT is_active FROM user_devices WHERE id = $1',
          [device],
        );
        expect(registration.is_active).toBe(true);
        if (outcome !== 'success')
          expect(await current['deliverOne'](claim)).toBe('SENT');
        expect(await delivery(id)).toMatchObject({
          status: 'SENT',
          lease_generation: '2',
          send_attempt_count: 2,
          locked_until: null,
        });
      } finally {
        finish(success(device));
        await job;
      }
    },
  );

  it('backs off retryable failures and terminates an owned final attempt', async () => {
    const { id, notification, user } = await seed(2);
    const service = worker(async ({ deviceId }) => ({
      deviceId,
      success: false,
      invalidToken: false,
      errorCode: 'messaging/internal-error',
    }));
    for (let index = 0; index < 3; index++) {
      expect(await service['claimPendingDeliveries'](1)).toHaveLength(1);
      await expire(id);
    }
    expect(await service.processPendingDeliveries()).toMatchObject({
      claimed: 1,
      retryScheduled: 1,
    });
    const retry = await delivery(id);
    expect(retry).toMatchObject({
      status: 'PENDING',
      lease_generation: '4',
      send_attempt_count: 1,
      locked_until: null,
      retry_in_future: true,
    });
    expect(
      retry.next_attempt_at.getTime() - retry.last_attempt_at.getTime(),
    ).toBeLessThan(15_000);
    expect(await service.processPendingDeliveries()).toMatchObject({
      claimed: 0,
    });
    await pool.query(
      "UPDATE notification_deliveries SET next_attempt_at = clock_timestamp() - interval '1 second' WHERE id = $1",
      [id],
    );
    expect(await service.processPendingDeliveries()).toMatchObject({
      claimed: 1,
      failed: 1,
    });
    expect(await delivery(id)).toMatchObject({
      status: 'FAILED',
      lease_generation: '5',
      send_attempt_count: 2,
      locked_until: null,
    });
    expect(await service.findByUser(user)).toMatchObject([
      { id: notification, isRead: false },
    ]);
    expect(await service.markAsRead(user, notification)).toMatchObject({
      id: notification,
      isRead: true,
    });
  });

  it('ignores an invalid-token result that arrives after a worker times out and a retry succeeds', async () => {
    const { id, device } = await seed();
    let finish!: (result: DevicePushResult) => void;
    const pending = new Promise<DevicePushResult>((resolve) => {
      finish = resolve;
    });
    const send = vi.fn(() => pending);
    const old = worker(send);
    Object.defineProperty(old, 'SEND_WAIT_MS', { value: 20 });
    const replacement = worker(async ({ deviceId }) => success(deviceId));

    try {
      expect(await old.processPendingDeliveries(1)).toMatchObject({
        claimed: 1,
        retryScheduled: 1,
      });
      expect(send).toHaveBeenCalledOnce();
      expect(await delivery(id)).toMatchObject({
        status: 'PENDING',
        send_attempt_count: 1,
        locked_until: null,
        last_error_code: 'messaging/worker-timeout',
      });
      await pool.query(
        "UPDATE notification_deliveries SET next_attempt_at = clock_timestamp() - interval '1 second' WHERE id = $1",
        [id],
      );
      expect(await replacement.processPendingDeliveries(1)).toMatchObject({
        claimed: 1,
        sent: 1,
      });
      finish({
        deviceId: device,
        success: false,
        invalidToken: true,
        errorCode: 'messaging/registration-token-not-registered',
      });
      await setImmediate();
      expect(await delivery(id)).toMatchObject({
        status: 'SENT',
        lease_generation: '2',
        send_attempt_count: 2,
        last_error_code: null,
      });
      const {
        rows: [registration],
      } = await pool.query('SELECT is_active FROM user_devices WHERE id = $1', [
        device,
      ]);
      expect(registration.is_active).toBe(true);
    } finally {
      finish(success(device));
    }
  });

  it('rejects an expired final failure and reaps the exhausted reservation', async () => {
    const { id } = await seed(1);
    const replacement = worker(async ({ deviceId }) => success(deviceId));
    const service = worker(async ({ deviceId }) => {
      expect(await replacement['claimPendingDeliveries'](1)).toEqual([]);
      await expire(id);
      return {
        deviceId,
        success: false,
        invalidToken: false,
        errorCode: 'messaging/internal-error',
      };
    });
    expect(await service.processPendingDeliveries(1)).toMatchObject({
      claimed: 1,
      claimLost: 1,
      failed: 0,
    });
    expect(await delivery(id)).toMatchObject({
      status: 'PROCESSING',
      lease_generation: '1',
      send_attempt_count: 1,
      failed_at: null,
    });
    expect(await replacement['claimPendingDeliveries'](1)).toEqual([]);
    expect(await delivery(id)).toMatchObject({
      status: 'FAILED',
      lease_generation: '1',
      send_attempt_count: 1,
      locked_until: null,
      last_error_code: 'DELIVERY_ATTEMPTS_EXHAUSTED',
    });
  });

  it('does not invoke Firebase when an active owner has no send budget left', async () => {
    const { id } = await seed(2);
    await pool.query(
      'UPDATE notification_deliveries SET send_attempt_count = 1 WHERE id = $1',
      [id],
    );
    const send = vi.fn(async ({ deviceId }: { deviceId: string }) =>
      success(deviceId),
    );
    const service = worker(send);
    const [claim] = await service['claimPendingDeliveries'](1);
    await pool.query(
      'UPDATE notification_deliveries SET max_attempts = 1 WHERE id = $1',
      [id],
    );
    const exhausted = await delivery(id);
    expect(await service['deliverOne'](claim)).toBe('CLAIM_LOST');
    expect(send).not.toHaveBeenCalled();
    expect(await delivery(id)).toEqual(exhausted);
  });

  it('preserves a replacement registration token after an owned invalid-token result', async () => {
    const { id, device } = await seed();
    const service = worker(async ({ deviceId }) => {
      await pool.query('UPDATE user_devices SET fcm_token = $1 WHERE id = $2', [
        'replacement-' + device,
        device,
      ]);
      return {
        deviceId,
        success: false,
        invalidToken: true,
        errorCode: 'messaging/registration-token-not-registered',
      };
    });
    expect(await service.processPendingDeliveries()).toMatchObject({
      claimed: 1,
      failed: 1,
    });
    expect(await delivery(id)).toMatchObject({
      status: 'FAILED',
      send_attempt_count: 1,
    });
    const {
      rows: [registration],
    } = await pool.query('SELECT is_active FROM user_devices WHERE id = $1', [
      device,
    ]);
    expect(registration.is_active).toBe(true);
  });

  it('cancels an inactive device delivery with ownership and never sends it', async () => {
    const { id, device } = await seed();
    await pool.query(
      'UPDATE user_devices SET is_active = false WHERE id = $1',
      [device],
    );
    const send = vi.fn(async ({ deviceId }: { deviceId: string }) =>
      success(deviceId),
    );
    expect(await worker(send).processPendingDeliveries()).toMatchObject({
      claimed: 1,
      cancelled: 1,
    });
    expect(send).not.toHaveBeenCalled();
    expect(await delivery(id)).toMatchObject({
      status: 'CANCELLED',
      lease_generation: '1',
      send_attempt_count: 0,
      last_attempt_at: null,
      locked_until: null,
    });
  });
});
