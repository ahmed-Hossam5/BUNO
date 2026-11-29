import { ConflictException, NotFoundException } from '@nestjs/common';
import { and, asc, eq, gt, inArray, isNull, ne, or } from 'drizzle-orm';

import type { databaseProvider } from '../../database/database.provider.js';
import { deviceCommands } from '../../database/schema/device-commands.schema.js';
import { maintenanceRecords } from '../../database/schema/maintenance.schema.js';
import { ports } from '../../database/schema/ports.schema.js';
import { powerBanks } from '../../database/schema/power-banks.schema.js';
import { rentals } from '../../database/schema/rentals.schema.js';
import { stations } from '../../database/schema/stations.schema.js';
import { transferMissionItems } from '../../database/schema/transfer-mission-items.schema.js';

type Database = Awaited<ReturnType<typeof databaseProvider.useFactory>>['db'];
type Tx = Parameters<Parameters<Database['transaction']>[0]>[0];

export interface InventoryActor {
  userId: string;
  ip: string | null;
}

export async function lockInventoryBank(tx: Tx, id: string) {
  const [bank] = await tx
    .select()
    .from(powerBanks)
    .where(eq(powerBanks.id, id))
    .for('no key update');
  if (!bank) throw new NotFoundException('Power Bank not found');
  return bank;
}

// A writer that changes bank custody locks the bank first. All port writers
// then lock the parent stations, followed by the ports, in UUID order.
export async function lockInventoryPorts(tx: Tx, portIds: readonly string[]) {
  const normalizedIds = portIds.map((id) => id.toLowerCase());
  const ids = [...new Set(normalizedIds)];
  const locations = await tx
    .select({ stationId: ports.stationId })
    .from(ports)
    .where(inArray(ports.id, ids));
  if (locations.length !== ids.length)
    throw new NotFoundException('Port not found');

  const stationIds = [...new Set(locations.map((port) => port.stationId))];
  const parents = await tx
    .select({ status: stations.status })
    .from(stations)
    .where(inArray(stations.id, stationIds))
    .orderBy(asc(stations.id))
    .for('no key update');
  if (parents.some((station) => station.status === 'MAINTENANCE')) {
    throw new ConflictException('Station is under maintenance');
  }

  const locked = await tx
    .select()
    .from(ports)
    .where(inArray(ports.id, ids))
    .orderBy(asc(ports.id))
    .for('no key update');
  return normalizedIds.map((id) => {
    const port = locked.find((row) => row.id === id);
    if (!port) throw new NotFoundException('Port not found');
    return port;
  });
}

export async function assertNoActiveMaintenance(
  tx: Tx,
  target: 'STATION' | 'PORT' | 'POWER_BANK',
  id: string,
) {
  const targetId =
    target === 'PORT'
      ? maintenanceRecords.portId
      : target === 'STATION'
        ? maintenanceRecords.stationId
        : maintenanceRecords.powerBankId;
  const [record] = await tx
    .select({ id: maintenanceRecords.id })
    .from(maintenanceRecords)
    .where(
      and(
        eq(targetId, id),
        eq(maintenanceRecords.targetType, target),
        inArray(maintenanceRecords.status, ['OPEN', 'IN_PROGRESS']),
      ),
    )
    .limit(1);
  if (record)
    throw new ConflictException('Target has an active maintenance record');
}

export async function assertPortUnoccupied(tx: Tx, portId: string) {
  const [bank] = await tx
    .select({ id: powerBanks.id })
    .from(powerBanks)
    .where(eq(powerBanks.currentPortId, portId))
    .limit(1);
  if (bank) throw new ConflictException('Port contains a Power Bank');
}

export async function assertInventoryUnreserved(
  tx: Tx,
  target: { portId: string } | { bankId: string } | { stationId: string },
) {
  const rentalTarget =
    'bankId' in target
      ? and(
          eq(rentals.powerBankId, target.bankId),
          inArray(rentals.status, ['PENDING', 'ACTIVE']),
        )
      : or(
          and(
            eq(rentals.status, 'PENDING'),
            'portId' in target
              ? eq(rentals.pickupPortId, target.portId)
              : eq(rentals.pickupStationId, target.stationId),
          ),
          and(
            eq(rentals.status, 'ACTIVE'),
            'portId' in target
              ? eq(rentals.returnPortId, target.portId)
              : eq(rentals.returnStationId, target.stationId),
          ),
        );
  const [rental] = await tx
    .select({ id: rentals.id })
    .from(rentals)
    .where(rentalTarget)
    .limit(1);
  if (rental) throw new ConflictException('Inventory is reserved by a rental');

  const [transfer] = await tx
    .select({ id: transferMissionItems.id })
    .from(transferMissionItems)
    .where(
      and(
        inArray(transferMissionItems.status, [
          'PENDING',
          'IN_TRANSIT',
          'FAILED',
        ]),
        'portId' in target
          ? or(
              eq(transferMissionItems.fromPortId, target.portId),
              eq(transferMissionItems.toPortId, target.portId),
            )
          : 'bankId' in target
            ? eq(transferMissionItems.powerBankId, target.bankId)
            : or(
                eq(transferMissionItems.fromStationId, target.stationId),
                eq(transferMissionItems.toStationId, target.stationId),
              ),
      ),
    )
    .limit(1);
  if (transfer)
    throw new ConflictException('Inventory is involved in an active transfer');
}

export async function assertNoActiveDeviceCommand(
  tx: Tx,
  stationId: string,
  portId?: string,
  excludeId?: string,
) {
  const [command] = await tx
    .select({ id: deviceCommands.id })
    .from(deviceCommands)
    .where(
      and(
        eq(deviceCommands.stationId, stationId),
        portId
          ? or(eq(deviceCommands.portId, portId), isNull(deviceCommands.portId))
          : undefined,
        inArray(deviceCommands.status, ['PENDING', 'SENT', 'ACKNOWLEDGED']),
        excludeId ? ne(deviceCommands.id, excludeId) : undefined,
        or(
          isNull(deviceCommands.expiresAt),
          gt(deviceCommands.expiresAt, new Date()),
        ),
      ),
    )
    .limit(1);
  if (command)
    throw new ConflictException(
      'An active device command exists for this target',
    );
}
