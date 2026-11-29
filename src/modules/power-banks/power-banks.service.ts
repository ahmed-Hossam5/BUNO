
import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import {
  asc,
  desc,
  eq,
} from 'drizzle-orm';

import { DATABASE_CONNECTION } from '../../database/database.constants.js';
import { isUniqueViolation } from '../../database/database-errors.js';
import type { databaseProvider } from '../../database/database.provider.js';

import { powerBanks } from '../../database/schema/power-banks.schema.js';
import { ports } from '../../database/schema/ports.schema.js';
import { stations } from '../../database/schema/stations.schema.js';
import { powerBankMovements } from '../../database/schema/power-bank-movements.schema.js';

import { AuditLogsService } from '../audit-logs/audit-logs.service.js';
import {
  assertInventoryUnreserved,
  assertNoActiveDeviceCommand,
  assertNoActiveMaintenance,
  assertPortUnoccupied,
  lockInventoryBank,
  lockInventoryPorts,
  type InventoryActor,
} from '../inventory/inventory-state.js';
import type { RelocatePowerBankDto } from './dto/relocate-power-bank.dto.js';
import { CreatePowerBankDto } from './dto/create-power-bank.dto.js';
import { PlacePowerBankDto } from './dto/place-power-bank.dto.js';

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;

@Injectable()
export class PowerBanksService {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,
    private readonly auditLogs: AuditLogsService,
  ) {}

  // ==========================================
  // GET ALL POWER BANKS
  // ==========================================

  async findAll() {
    const result = await this.connection.db
      .select({
        powerBank: powerBanks,
        currentPort: ports,
      })
      .from(powerBanks)
      .leftJoin(
        ports,
        eq(powerBanks.currentPortId, ports.id),
      )
      .orderBy(asc(powerBanks.createdAt));

    return result.map(({ powerBank, currentPort }) => ({
      ...powerBank,
      currentPort,
    }));
  }

  // ==========================================
  // GET POWER BANK BY ID
  // ==========================================

  async findOne(id: string) {
    const [result] = await this.connection.db
      .select({
        powerBank: powerBanks,
        currentPort: ports,
      })
      .from(powerBanks)
      .leftJoin(
        ports,
        eq(powerBanks.currentPortId, ports.id),
      )
      .where(eq(powerBanks.id, id))
      .limit(1);

    if (!result) {
      throw new NotFoundException(
        'Power Bank not found',
      );
    }

    return {
      ...result.powerBank,
      currentPort: result.currentPort,
    };
  }

  // ==========================================
  // CREATE POWER BANK
  // ==========================================

  async create(dto: CreatePowerBankDto, actor: InventoryActor) {
    const deviceIdentifier = dto.deviceIdentifier.trim();

    if (!deviceIdentifier) {
      throw new BadRequestException(
        'Device identifier cannot be empty',
      );
    }

    try {
      return await this.connection.db.transaction(async (tx) => {
        const [powerBank] = await tx.insert(powerBanks).values({ deviceIdentifier }).returning();
        await this.auditLogs.record({
          userId: actor.userId,
          action: 'CREATE',
          entityType: 'power_bank',
          entityId: powerBank.id,
          newValues: powerBank,
          ipAddress: actor.ip,
        }, tx);
        return powerBank;
      });

    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'A Power Bank with this identifier already exists',
        );
      }

      throw error;
    }
  }

  // ==========================================
  // INITIAL PLACEMENT
  // Place Power Bank inside a Port
  // ==========================================

  async place(id: string, dto: PlacePowerBankDto, actor: InventoryActor) {
    return this.move(id, null, dto.portId, 'INITIAL_PLACEMENT', actor);
  }

  async relocate(id: string, dto: RelocatePowerBankDto, actor: InventoryActor) {
    return this.move(id, dto.fromPortId?.toLowerCase() ?? null, dto.toPortId, 'RELOCATION', actor);
  }

  private async move(
    id: string,
    fromPortId: string | null,
    toPortId: string,
    movementType: 'INITIAL_PLACEMENT' | 'RELOCATION',
    actor: InventoryActor,
  ) {
    if (fromPortId === toPortId.toLowerCase()) {
      throw new BadRequestException('Source and destination ports must differ');
    }

    return this.connection.db.transaction(async (tx) => {
      const bank = await lockInventoryBank(tx, id);
      if (bank.status !== 'AVAILABLE') {
        throw new ConflictException('Power Bank must be AVAILABLE to change its placement');
      }
      if (bank.currentPortId !== fromPortId) {
        throw new ConflictException('Power Bank is not assigned to the specified source');
      }

      const [previousMovement] = await tx.select({ id: powerBankMovements.id })
        .from(powerBankMovements).where(eq(powerBankMovements.powerBankId, bank.id)).limit(1);
      if (movementType === 'INITIAL_PLACEMENT' && previousMovement) {
        throw new ConflictException('Initial placement has already been performed for this Power Bank');
      }
      if (movementType === 'RELOCATION' && !previousMovement) {
        throw new ConflictException('Power Bank has no movement history. Use initial placement');
      }

      await assertNoActiveMaintenance(tx, 'POWER_BANK', bank.id);
      await assertInventoryUnreserved(tx, { bankId: bank.id });

      const [destination, source] = await lockInventoryPorts(
        tx, fromPortId ? [toPortId, fromPortId] : [toPortId],
      );
      for (const port of source ? [source, destination] : [destination]) {
        await assertNoActiveMaintenance(tx, 'PORT', port.id);
        await assertInventoryUnreserved(tx, { portId: port.id });
        await assertNoActiveDeviceCommand(tx, port.stationId, port.id);
      }
      if (source && source.status !== 'OCCUPIED') {
        throw new ConflictException('Source port occupancy is inconsistent');
      }
      if (destination.status !== 'EMPTY') {
        throw new ConflictException('Destination port is not EMPTY');
      }
      await assertPortUnoccupied(tx, destination.id);

      const updatedAt = new Date();
      if (source) {
        await tx.update(ports).set({ status: 'EMPTY', updatedAt }).where(eq(ports.id, source.id));
      }
      const [currentPort] = await tx.update(ports)
        .set({ status: 'OCCUPIED', updatedAt }).where(eq(ports.id, destination.id)).returning();
      const [updatedBank] = await tx.update(powerBanks)
        .set({ currentPortId: destination.id, updatedAt }).where(eq(powerBanks.id, bank.id)).returning();
      const [movement] = await tx.insert(powerBankMovements).values({
        powerBankId: bank.id,
        fromStationId: source?.stationId ?? null,
        fromPortId,
        toStationId: destination.stationId,
        toPortId: destination.id,
        performedBy: actor.userId,
        movementType,
        notes: movementType === 'INITIAL_PLACEMENT' ? 'Initial Power Bank placement' : null,
      }).returning();

      await this.auditLogs.record({
        userId: actor.userId,
        action: 'UPDATE',
        entityType: 'power_bank',
        entityId: bank.id,
        oldValues: {
          currentPortId: bank.currentPortId,
          sourcePortStatus: source?.status ?? null,
          destinationPortStatus: destination.status,
        },
        newValues: {
          currentPortId: updatedBank.currentPortId,
          sourcePortStatus: source ? 'EMPTY' : null,
          destinationPortStatus: currentPort.status,
          movementId: movement.id,
          movementType,
        },
        ipAddress: actor.ip,
      }, tx);
      return { ...updatedBank, currentPort, movement };
    });
  }

  // ==========================================
  // GET POWER BANKS BY STATION
  // ==========================================

  async findByStation(stationId: string) {
    // 1. Check if station exists

    const [station] = await this.connection.db
      .select({
        id: stations.id,
      })
      .from(stations)
      .where(eq(stations.id, stationId))
      .limit(1);

    if (!station) {
      throw new NotFoundException(
        'Station not found',
      );
    }

    // 2. Get Power Banks currently located
    // in this station

    const result = await this.connection.db
      .select({
        powerBank: powerBanks,
        port: ports,
      })
      .from(powerBanks)
      .innerJoin(
        ports,
        eq(powerBanks.currentPortId, ports.id),
      )
      .where(eq(ports.stationId, stationId))
      .orderBy(asc(ports.portNumber));

    return result.map(({ powerBank, port }) => ({
      ...powerBank,
      currentPort: port,
    }));
  }

  // ==========================================
  // GET POWER BANK MOVEMENT HISTORY
  // ==========================================

  async findMovements(powerBankId: string) {
    // 1. Check Power Bank exists

    const [powerBank] = await this.connection.db
      .select({
        id: powerBanks.id,
      })
      .from(powerBanks)
      .where(eq(powerBanks.id, powerBankId))
      .limit(1);

    if (!powerBank) {
      throw new NotFoundException(
        'Power Bank not found',
      );
    }

    // 2. Get movement history

    return this.connection.db
      .select()
      .from(powerBankMovements)
      .where(
        eq(
          powerBankMovements.powerBankId,
          powerBankId,
        ),
      )
      .orderBy(desc(powerBankMovements.createdAt));
  }
}
