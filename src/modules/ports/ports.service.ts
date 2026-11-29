
import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { asc, eq } from 'drizzle-orm';

import { DATABASE_CONNECTION } from '../../database/database.constants.js';
import type { databaseProvider } from '../../database/database.provider.js';

import { ports } from '../../database/schema/ports.schema.js';
import { stations } from '../../database/schema/stations.schema.js';

import { AuditLogsService } from '../audit-logs/audit-logs.service.js';
import {
  assertInventoryUnreserved,
  assertNoActiveDeviceCommand,
  assertNoActiveMaintenance,
  assertPortUnoccupied,
  lockInventoryPorts,
  type InventoryActor,
} from '../inventory/inventory-state.js';
import { MANUAL_PORT_STATUSES, UpdatePortStatusDto } from './dto/update-port-status.dto.js';

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;

@Injectable()
export class PortsService {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,
    private readonly auditLogs: AuditLogsService,
  ) {}

  // ==========================================
  // GET ALL PORTS
  // ==========================================

  async findAll() {
    return this.connection.db
      .select()
      .from(ports)
      .orderBy(
        asc(ports.stationId),
        asc(ports.portNumber),
      );
  }

  // ==========================================
  // GET ONE PORT BY ID
  // ==========================================

  async findOne(id: string) {
    const [port] = await this.connection.db
      .select()
      .from(ports)
      .where(eq(ports.id, id))
      .limit(1);

    if (!port) {
      throw new NotFoundException('Port not found');
    }

    return port;
  }

  // ==========================================
  // GET PORTS BY STATION
  // ==========================================

  async findByStation(stationId: string) {
    // 1. Check if station exists
    const [station] = await this.connection.db
      .select()
      .from(stations)
      .where(eq(stations.id, stationId))
      .limit(1);

    if (!station) {
      throw new NotFoundException('Station not found');
    }

    // 2. Get station ports
    return this.connection.db
      .select()
      .from(ports)
      .where(eq(ports.stationId, stationId))
      .orderBy(asc(ports.portNumber));
  }

  // ==========================================
  // UPDATE PORT STATUS
  // ==========================================

  async updateStatus(id: string, dto: UpdatePortStatusDto, actor: InventoryActor) {
    if (!MANUAL_PORT_STATUSES.includes(dto.status)) {
      throw new BadRequestException('Status must be EMPTY or DISABLED');
    }

    return this.connection.db.transaction(async (tx) => {
      const [port] = await lockInventoryPorts(tx, [id]);
      await assertNoActiveMaintenance(tx, 'PORT', port.id);
      if (port.status !== 'EMPTY' && port.status !== 'DISABLED') {
        throw new ConflictException('Only EMPTY or DISABLED ports can be changed manually');
      }
      await assertPortUnoccupied(tx, port.id);

      if (port.status === dto.status) {
        return port;
      }
      await assertInventoryUnreserved(tx, { portId: port.id });
      await assertNoActiveDeviceCommand(tx, port.stationId, port.id);

      const [updatedPort] = await tx.update(ports)
        .set({ status: dto.status, updatedAt: new Date() })
        .where(eq(ports.id, port.id))
        .returning();

      await this.auditLogs.record({
        userId: actor.userId,
        action: 'STATUS_CHANGE',
        entityType: 'port',
        entityId: port.id,
        oldValues: { status: port.status },
        newValues: { status: updatedPort.status },
        ipAddress: actor.ip,
      }, tx);

      return updatedPort;
    });
  }
}
