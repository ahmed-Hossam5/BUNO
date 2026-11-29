import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { and, eq, isNull, sql } from 'drizzle-orm';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';

import { DATABASE_CONNECTION } from '../../database/database.constants.js';
import type { databaseProvider } from '../../database/database.provider.js';
import { stationDeviceCredentials } from '../../database/schema/station-device-credentials.schema.js';
import { stations } from '../../database/schema/stations.schema.js';
import { AuditLogsService } from '../audit-logs/audit-logs.service.js';
import type { InventoryActor } from '../inventory/inventory-state.js';

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;
type Tx = Parameters<Parameters<DatabaseConnection['db']['transaction']>[0]>[0];

const credentials = stationDeviceCredentials;
const credentialMetadata = {
  issuedAt: credentials.issuedAt,
  revokedAt: credentials.revokedAt,
};
const hashCredential = (key: string) =>
  createHash('sha256').update(key).digest();

@Injectable()
export class StationDeviceCredentialsService {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,
    private readonly auditLogs: AuditLogsService,
  ) {}

  async issue(stationId: string, actor: InventoryActor) {
    const deviceKey = randomBytes(32).toString('base64url');
    const keyHash = hashCredential(deviceKey).toString('hex');

    return this.connection.db.transaction(async (tx) => {
      await this.lockStation(tx, stationId);
      const [previous] = await tx
        .select(credentialMetadata)
        .from(credentials)
        .where(eq(credentials.stationId, stationId));
      const issuedAt = new Date();
      await tx
        .insert(credentials)
        .values({ stationId, keyHash, issuedAt })
        .onConflictDoUpdate({
          target: credentials.stationId,
          set: { keyHash, issuedAt, revokedAt: null, lastUsedAt: null },
        });
      await this.auditLogs.record(
        {
          userId: actor.userId,
          action: previous ? 'UPDATE' : 'CREATE',
          entityType: 'station_device_credential',
          entityId: stationId,
          oldValues: previous,
          newValues: { issuedAt, revokedAt: null },
          ipAddress: actor.ip,
        },
        tx,
      );

      return { stationId, deviceKey, issuedAt };
    });
  }

  async revoke(stationId: string, actor: InventoryActor) {
    await this.connection.db.transaction(async (tx) => {
      await this.lockStation(tx, stationId);
      const [revoked] = await tx
        .update(credentials)
        .set({ revokedAt: new Date() })
        .where(
          and(
            eq(credentials.stationId, stationId),
            isNull(credentials.revokedAt),
          ),
        )
        .returning(credentialMetadata);
      if (!revoked) return;

      await this.auditLogs.record(
        {
          userId: actor.userId,
          action: 'STATUS_CHANGE',
          entityType: 'station_device_credential',
          entityId: stationId,
          oldValues: { issuedAt: revoked.issuedAt, revokedAt: null },
          newValues: revoked,
          ipAddress: actor.ip,
        },
        tx,
      );
    });
  }

  async authenticate(stationId: string, key: string): Promise<boolean> {
    if (!/^[A-Za-z0-9_-]{43}$/.test(key)) return false;
    const { db } = this.connection;
    const [record] = await db
      .select({ keyHash: credentials.keyHash })
      .from(credentials)
      .where(
        and(
          eq(credentials.stationId, stationId),
          isNull(credentials.revokedAt),
        ),
      );
    if (!record) return false;

    const expected = Buffer.from(record.keyHash, 'hex');
    const actual = hashCredential(key);
    if (expected.length !== actual.length || !timingSafeEqual(expected, actual))
      return false;

    // Recheck the verified digest atomically so a concurrent rotation or
    // revocation between the lookup and the timestamp write denies access.
    const [accepted] = await db
      .update(credentials)
      .set({ lastUsedAt: sql`clock_timestamp()` })
      .where(
        and(
          eq(credentials.stationId, stationId),
          eq(credentials.keyHash, record.keyHash),
          isNull(credentials.revokedAt),
        ),
      )
      .returning({ stationId: credentials.stationId });
    return Boolean(accepted);
  }

  private async lockStation(tx: Tx, stationId: string) {
    const [station] = await tx
      .select({ id: stations.id })
      .from(stations)
      .where(eq(stations.id, stationId))
      .for('no key update');
    if (!station) throw new NotFoundException('Station not found');
  }
}
