import { pgTable, timestamp, uuid, varchar } from 'drizzle-orm/pg-core';

import { stations } from './stations.schema.js';

export const stationDeviceCredentials = pgTable('station_device_credentials', {
  stationId: uuid('station_id')
    .primaryKey()
    .references(() => stations.id, { onDelete: 'cascade' }),
  keyHash: varchar('key_hash', { length: 64 })
    .notNull()
    .unique('station_device_credentials_key_hash_unique'),
  issuedAt: timestamp('issued_at', { withTimezone: true })
    .defaultNow()
    .notNull(),
  revokedAt: timestamp('revoked_at', { withTimezone: true }),
  lastUsedAt: timestamp('last_used_at', { withTimezone: true }),
});
