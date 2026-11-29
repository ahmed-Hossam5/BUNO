
import {
  Inject,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';

import {
  and,
  asc,
  desc,
  eq,
  gt,
  inArray,
  isNull,
  lte,
  or,
  sql,
} from 'drizzle-orm';
import type { PgUpdateSetSource } from 'drizzle-orm/pg-core';

import {
  notifications,
  notificationTypeEnum,
} from '../../database/schema/notifications.schema.js';

import {
  userDevices,
} from '../../database/schema/user-devices.schema.js';

import {
  notificationDeliveries,
} from '../../database/schema/notification-deliveries.schema.js';

import {
  DATABASE_CONNECTION,
} from '../../database/database.constants.js';

import type {
  databaseProvider,
} from '../../database/database.provider.js';

import {
  FirebaseMessagingService,
  type DevicePushResult,
} from './firebase/firebase-messaging.service.js';

// ==========================================
// DATABASE CONNECTION TYPE
// ==========================================

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;

// ==========================================
// TYPES
// ==========================================

type NotificationType =
  (typeof notificationTypeEnum.enumValues)[number];

export interface CreateNotificationInput {
  userId: string;

  type: NotificationType;

  title: string;

  message: string;

  data?: Record<string, string>;
}

interface ClaimedDelivery {
  deliveryId: string;
  leaseGeneration: bigint;
  sendAttemptCount: number;

  deviceId: string;
  fcmToken: string;
  deviceIsActive: boolean;

  title: string;
  message: string;
  notificationData: unknown;
}

type DeliveryOutcome =
  | 'SENT'
  | 'RETRY_SCHEDULED'
  | 'FAILED'
  | 'CANCELLED'
  | 'CLAIM_LOST';

// ==========================================
// NOTIFICATIONS SERVICE
// ==========================================

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(
    NotificationsService.name,
  );

  private readonly DELIVERY_LEASE_MS = 120_000;
  private readonly SEND_WAIT_MS = 90_000;

  private readonly MAX_PROCESSING_BATCH = 50;

  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,

    private readonly firebaseMessagingService: FirebaseMessagingService,
  ) {}

  // ==========================================
  // 1. CREATE NOTIFICATION
  // ==========================================

  async createForUser(
    input: CreateNotificationInput,
  ) {
    return this.connection.db.transaction(
      async (tx) => {

        // Create notification record

        const [notification] = await tx
          .insert(notifications)
          .values({
            userId: input.userId,
            type: input.type,
            title: input.title,
            message: input.message,
            data: input.data ?? null,
          })
          .returning();

        if (!notification) {
          throw new Error(
            'Failed to create notification',
          );
        }

        // Get active user devices

        const devices = await tx
          .select({
            id: userDevices.id,
          })
          .from(userDevices)
          .where(
            and(
              eq(userDevices.userId, input.userId),
              eq(userDevices.isActive, true),
            ),
          );

        // Create one delivery per device

        if (devices.length > 0) {
          await tx
            .insert(notificationDeliveries)
            .values(
              devices.map((device) => ({
                notificationId: notification.id,
                userDeviceId: device.id,
              })),
            );
        }

        return {
          notification,
          deliveriesCreated: devices.length,
        };
      },
    );
  }

  // ==========================================
  // 2. GET USER NOTIFICATIONS
  // ==========================================

  async findByUser(
    userId: string,
    limit = 20,
  ) {
    const safeLimit = Number.isFinite(limit)
      ? Math.min(
          Math.max(Math.trunc(limit), 1),
          100,
        )
      : 20;

    return this.connection.db
      .select()
      .from(notifications)
      .where(
        eq(notifications.userId, userId),
      )
      .orderBy(
        desc(notifications.createdAt),
      )
      .limit(safeLimit);
  }

  // ==========================================
  // 3. MARK NOTIFICATION AS READ
  // ==========================================

  async markAsRead(
    userId: string,
    notificationId: string,
  ) {
    const now = new Date();

    const [updated] = await this.connection.db
      .update(notifications)
      .set({
        isRead: true,
        readAt: now,
      })
      .where(
        and(
          eq(notifications.id, notificationId),
          eq(notifications.userId, userId),
        ),
      )
      .returning();

    if (!updated) {
      throw new NotFoundException(
        'Notification not found',
      );
    }

    return updated;
  }

  // ==========================================
  // 4. PROCESS PENDING DELIVERIES
  // ==========================================

  async processPendingDeliveries(
    batchSize = 25,
  ) {
    const safeBatchSize = Math.min(
      Math.max(Math.trunc(batchSize), 1),
      this.MAX_PROCESSING_BATCH,
    );

    // Claim deliveries atomically

    const deliveries =
      await this.claimPendingDeliveries(
        safeBatchSize,
      );

    if (deliveries.length === 0) {
      return {
        claimed: 0,
        sent: 0,
        retryScheduled: 0,
        failed: 0,
        cancelled: 0,
        claimLost: 0,
        processingErrors: 0,
      };
    }

    // Process independently

    const results = await Promise.allSettled(
      deliveries.map((delivery) =>
        this.deliverOne(delivery),
      ),
    );

    const summary = {
      claimed: deliveries.length,
      sent: 0,
      retryScheduled: 0,
      failed: 0,
      cancelled: 0,
      claimLost: 0,
      processingErrors: 0,
    };

    for (const result of results) {
      if (result.status === 'rejected') {
        summary.processingErrors++;

        this.logger.error('Delivery processing failed');

        continue;
      }

      switch (result.value) {
        case 'SENT':
          summary.sent++;
          break;

        case 'RETRY_SCHEDULED':
          summary.retryScheduled++;
          break;

        case 'FAILED':
          summary.failed++;
          break;

        case 'CANCELLED':
          summary.cancelled++;
          break;

        case 'CLAIM_LOST':
          summary.claimLost++;
          break;
      }
    }

    return summary;
  }

  // ==========================================
  // 5. CLAIM PENDING DELIVERIES
  // ==========================================

  private async claimPendingDeliveries(batchSize: number): Promise<ClaimedDelivery[]> {
    const clock = sql<Date>`clock_timestamp()`;
    const expired = and(
      eq(notificationDeliveries.status, 'PROCESSING'),
      or(isNull(notificationDeliveries.lockedUntil), lte(notificationDeliveries.lockedUntil, clock)),
    );
    const pending = eq(notificationDeliveries.status, 'PENDING');
    const sendsRemaining = sql`${notificationDeliveries.sendAttemptCount} < ${notificationDeliveries.maxAttempts}`;
    const sendsExhausted = sql`${notificationDeliveries.sendAttemptCount} >= ${notificationDeliveries.maxAttempts}`;

    return this.connection.db.transaction(async (tx) => {
      // The reaper only takes exhausted pending rows or expired ownership.
      // PostgreSQL rechecks the predicate against a concurrently updated row.
      await tx.update(notificationDeliveries).set({
        status: 'FAILED',
        failedAt: clock,
        lockedUntil: null,
        lastErrorCode: 'DELIVERY_ATTEMPTS_EXHAUSTED',
        lastErrorMessage: 'Maximum delivery attempts reached.',
        updatedAt: clock,
      }).where(and(or(pending, expired), sendsExhausted));

      const candidates = await tx.select({ id: notificationDeliveries.id })
        .from(notificationDeliveries)
        .where(and(
          or(and(pending, lte(notificationDeliveries.nextAttemptAt, clock)), expired),
          sendsRemaining,
        ))
        .orderBy(asc(notificationDeliveries.nextAttemptAt), asc(notificationDeliveries.createdAt))
        .limit(batchSize)
        .for('update', { skipLocked: true });

      if (candidates.length === 0) return [];
      const ids = candidates.map(({ id }) => id);

      await tx.update(notificationDeliveries).set({
        status: 'PROCESSING',
        leaseGeneration: sql`${notificationDeliveries.leaseGeneration} + 1`,
        lockedUntil: this.leaseDeadline(),
        updatedAt: clock,
      }).where(inArray(notificationDeliveries.id, ids));

      return tx.select({
        deliveryId: notificationDeliveries.id,
        leaseGeneration: notificationDeliveries.leaseGeneration,
        sendAttemptCount: notificationDeliveries.sendAttemptCount,
        deviceId: userDevices.id,
        fcmToken: userDevices.fcmToken,
        deviceIsActive: userDevices.isActive,
        title: notifications.title,
        message: notifications.message,
        notificationData: notifications.data,
      }).from(notificationDeliveries)
        .innerJoin(notifications, eq(notificationDeliveries.notificationId, notifications.id))
        .innerJoin(userDevices, eq(notificationDeliveries.userDeviceId, userDevices.id))
        .where(inArray(notificationDeliveries.id, ids));
    });
  }

  private leaseDeadline() {
    return sql<Date>`clock_timestamp() + ${this.DELIVERY_LEASE_MS} * interval '1 millisecond'`;
  }

  private ownsClaim(delivery: ClaimedDelivery) {
    return and(
      eq(notificationDeliveries.id, delivery.deliveryId),
      eq(notificationDeliveries.status, 'PROCESSING'),
      eq(notificationDeliveries.leaseGeneration, delivery.leaseGeneration),
      gt(notificationDeliveries.lockedUntil, sql`clock_timestamp()`),
    );
  }

  private async reserveSendAttempt(delivery: ClaimedDelivery) {
    const clock = sql<Date>`clock_timestamp()`;
    const [reservation] = await this.connection.db.update(notificationDeliveries)
      .set({
        sendAttemptCount: sql`${notificationDeliveries.sendAttemptCount} + 1`,
        lastAttemptAt: clock,
        lockedUntil: this.leaseDeadline(),
        updatedAt: clock,
      })
      .where(and(
        this.ownsClaim(delivery),
        eq(notificationDeliveries.sendAttemptCount, delivery.sendAttemptCount),
        sql`${notificationDeliveries.sendAttemptCount} < ${notificationDeliveries.maxAttempts}`,
      ))
      .returning({
        sendAttemptCount: notificationDeliveries.sendAttemptCount,
        maxAttempts: notificationDeliveries.maxAttempts,
      });
    return reservation;
  }

  private async finishClaim(
    delivery: ClaimedDelivery,
    changes: PgUpdateSetSource<typeof notificationDeliveries>,
    executor: Pick<DatabaseConnection['db'], 'update'> = this.connection.db,
  ) {
    const [updated] = await executor.update(notificationDeliveries)
      .set({ ...changes, lockedUntil: null, updatedAt: sql`clock_timestamp()` })
      .where(this.ownsClaim(delivery))
      .returning({ id: notificationDeliveries.id });
    return Boolean(updated);
  }

  private async deliverOne(delivery: ClaimedDelivery): Promise<DeliveryOutcome> {
    if (!delivery.deviceIsActive) {
      return await this.finishClaim(delivery, { status: 'CANCELLED' })
        ? 'CANCELLED' : 'CLAIM_LOST';
    }

    // Renew the lease and reserve at most one invocation for this claim.
    const reservation = await this.reserveSendAttempt(delivery);
    if (!reservation) return 'CLAIM_LOST';
    const result = await this.sendWithDeadline(delivery);
    const clock = sql<Date>`clock_timestamp()`;

    if (result.success) {
      return await this.finishClaim(delivery, {
        status: 'SENT', sentAt: clock, lastErrorCode: null, lastErrorMessage: null,
      }) ? 'SENT' : 'CLAIM_LOST';
    }

    const errorCode = result.errorCode && /^messaging\/[a-z-]{1,80}$/.test(result.errorCode)
      ? result.errorCode : 'messaging/unknown-error';
    if (result.invalidToken) {
      return this.connection.db.transaction(async (tx) => {
        const updated = await this.finishClaim(delivery, {
          status: 'FAILED',
          failedAt: clock,
          lastErrorCode: errorCode,
          lastErrorMessage: 'Firebase rejected the device registration token.',
        }, tx);
        if (!updated) return 'CLAIM_LOST';

        // Avoid disabling a replacement token registered during the send.
        await tx.update(userDevices).set({ isActive: false, updatedAt: clock })
          .where(and(
            eq(userDevices.id, delivery.deviceId),
            eq(userDevices.fcmToken, delivery.fcmToken),
          ));
        return 'FAILED';
      });
    }

    const exhausted = reservation.sendAttemptCount >= reservation.maxAttempts;
    const updated = await this.finishClaim(delivery, {
      status: exhausted ? 'FAILED' : 'PENDING',
      failedAt: exhausted ? clock : null,
      nextAttemptAt: exhausted ? clock : this.calculateNextRetry(reservation.sendAttemptCount),
      lastErrorCode: errorCode,
      lastErrorMessage: 'Firebase delivery did not complete successfully.',
    });
    if (!updated) return 'CLAIM_LOST';
    return exhausted ? 'FAILED' : 'RETRY_SCHEDULED';
  }

  private async sendWithDeadline(delivery: ClaimedDelivery) {
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      const timeout = new Promise<DevicePushResult>((resolve) => {
        timer = setTimeout(() => resolve({
          deviceId: delivery.deviceId,
          success: false,
          invalidToken: false,
          errorCode: 'messaging/worker-timeout',
        }), this.SEND_WAIT_MS);
      });
      return await Promise.race([
        this.firebaseMessagingService.sendToDevice(
          { deviceId: delivery.deviceId, token: delivery.fcmToken },
          {
            title: delivery.title,
            body: delivery.message,
            data: this.toFcmData(delivery.notificationData),
          },
        ),
        timeout,
      ]);
    } finally {
      clearTimeout(timer);
    }
  }

  // ==========================================
  // 7. EXPONENTIAL BACKOFF
  // ==========================================

  private calculateNextRetry(
    sendAttemptCount: number,
  ): Date {
    const baseDelay = 5_000;

    const maxDelay = 15 * 60 * 1000;

    const exponent = Math.max(
      0,
      sendAttemptCount - 1,
    );

    const delay = Math.min(
      maxDelay,
      baseDelay * Math.pow(2, exponent),
    );

    // Add random jitter to avoid
    // simultaneous retry bursts.

    const jitter = 0.8 + Math.random() * 0.4;

    return new Date(
      Date.now() + Math.round(delay * jitter),
    );
  }

  // ==========================================
  // 8. CONVERT JSON DATA TO FCM DATA
  // ==========================================

  private toFcmData(
    value: unknown,
  ): Record<string, string> | undefined {
    if (
      !value ||
      typeof value !== 'object' ||
      Array.isArray(value)
    ) {
      return undefined;
    }

    const entries = Object.entries(
      value as Record<string, unknown>,
    );

    return Object.fromEntries(
      entries
        .filter(
          ([, item]) =>
            item !== null &&
            item !== undefined,
        )
        .map(([key, item]) => [
          key,
          typeof item === 'string'
            ? item
            : typeof item === 'object'
              ? JSON.stringify(item) ?? ''
              : String(item),
        ]),
    );
  }
}
