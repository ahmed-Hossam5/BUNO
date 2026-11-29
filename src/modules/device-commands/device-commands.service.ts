import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  UnauthorizedException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import {
  and,
  asc,
  count,
  desc,
  eq,
  gt,
  inArray,
  isNull,
  lte,
  or,
  type SQL,
} from 'drizzle-orm';

import { DATABASE_CONNECTION } from '../../database/database.constants.js';
import { isUniqueViolation } from '../../database/database-errors.js';
import type { databaseProvider } from '../../database/database.provider.js';

import {
  deviceCommands,
  deviceCommandStatusEnum,
  deviceCommandTypeEnum,
} from '../../database/schema/device-commands.schema.js';

import { stations } from '../../database/schema/stations.schema.js';
import { ports } from '../../database/schema/ports.schema.js';
import { powerBanks } from '../../database/schema/power-banks.schema.js';

import { AuditLogsService } from '../audit-logs/audit-logs.service.js';
import type { AuthenticatedUser } from '../auth/strategies/jwt.strategy.js';
import {
  assertInventoryUnreserved,
  assertNoActiveDeviceCommand,
  assertNoActiveMaintenance,
} from '../inventory/inventory-state.js';

import type { CreateDeviceCommandDto } from './dto/create-device-command.dto.js';
import type { FindDeviceCommandsQueryDto } from './dto/find-device-commands-query.dto.js';
import type { ReportCommandResultDto } from './dto/report-command-result.dto.js';

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;

type Tx = Parameters<Parameters<DatabaseConnection['db']['transaction']>[0]>[0];

export type DeviceCommandStatus =
  (typeof deviceCommandStatusEnum.enumValues)[number];

export type DeviceCommandType =
  (typeof deviceCommandTypeEnum.enumValues)[number];

interface CommandActor extends Pick<AuthenticatedUser, 'userId' | 'role'> {
  ip: string | null;
}

// ==========================================
// STATE MACHINE
// ==========================================
//
//  PENDING ──► SENT ──► ACKNOWLEDGED ──► SUCCEEDED
//     │          │            │       └─► FAILED
//     │          └────────────┴─────────► TIMED_OUT
//     └──► CANCELLED (only while still PENDING)
//
// A device may report SUCCEEDED/FAILED straight from SENT
// (skipping ACKNOWLEDGED), and may report a late result for a
// TIMED_OUT command because the physical outcome is the truth.

const ACTIVE_STATUSES: DeviceCommandStatus[] = [
  'PENDING',
  'SENT',
  'ACKNOWLEDGED',
];

const DEFAULT_TTL_SECONDS: Record<DeviceCommandType, number> = {
  RELEASE_POWER_BANK: 60,
  STOP_CHARGING: 300,
  RESTART_STATION: 300,
  LOCK_PORT: 300,
  UNLOCK_PORT: 300,
};

const MAX_PAYLOAD_BYTES = 4096;
const POLL_BATCH_SIZE = 20;

@Injectable()
export class DeviceCommandsService {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,

    @Inject(AuditLogsService)
    private readonly auditLogs: AuditLogsService,
  ) {}

  // ==========================================
  // CREATE COMMAND
  // Staff-initiated commands
  // ==========================================

  async create(dto: CreateDeviceCommandDto, actor: CommandActor) {
    this.requireAdministrator(actor);
    if (!deviceCommandTypeEnum.enumValues.includes(dto.commandType)) {
      throw new BadRequestException('Unsupported device command type');
    }
    if (
      dto.payload !== undefined &&
      Buffer.byteLength(JSON.stringify(dto.payload)) > MAX_PAYLOAD_BYTES
    ) {
      throw new BadRequestException(
        `Payload must not exceed ${MAX_PAYLOAD_BYTES} bytes`,
      );
    }

    const isStationCommand = dto.commandType === 'RESTART_STATION';

    if (isStationCommand && dto.portId) {
      throw new BadRequestException('RESTART_STATION must not specify a port');
    }

    if (!isStationCommand && !dto.portId) {
      throw new BadRequestException(`${dto.commandType} requires a portId`);
    }

    try {
      return await this.connection.db.transaction(async (tx) => {
        const station = await this.lockStation(tx, dto.stationId);
        await this.expireStale(tx, eq(deviceCommands.stationId, station.id));

        const portId = dto.portId?.toLowerCase() ?? null;
        const powerBankId = await this.validateTarget(tx, station, dto.commandType, portId);
        await assertNoActiveDeviceCommand(tx, station.id, portId ?? undefined);

        // 5. Insert command

        const ttlSeconds =
          dto.ttlSeconds ?? DEFAULT_TTL_SECONDS[dto.commandType];

        const expiresAt = new Date(Date.now() + ttlSeconds * 1000);

        const [command] = await tx
          .insert(deviceCommands)
          .values({
            stationId: dto.stationId,
            portId,
            powerBankId,
            requestedBy: actor.userId,
            commandType: dto.commandType,
            payload: dto.payload ?? null,
            expiresAt,
          })
          .returning();

        // 6. Audit (same transaction)

        await this.auditLogs.record(
          {
            userId: actor.userId,
            action: 'COMMAND',
            entityType: 'device_command',
            entityId: command.id,
            newValues: {
              commandId: command.commandId,
              commandType: command.commandType,
              stationId: command.stationId,
              portId: command.portId,
              powerBankId: command.powerBankId,
              status: command.status,
              expiresAt: command.expiresAt,
            },
            ipAddress: actor.ip,
          },
          tx,
        );

        return command;
      });
    } catch (error) {
      // Safety net: the partial unique indexes
      // (device_commands_active_*_unique) enforce the rule
      // even if two requests race past the checks above.
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          isStationCommand
            ? 'A restart command is already active for this station'
            : 'Another command is already active for this port',
        );
      }

      throw error;
    }
  }

  // ==========================================
  // LIST COMMANDS
  // ==========================================

  async findAll(query: FindDeviceCommandsQueryDto, actor: Pick<AuthenticatedUser, 'role'>) {
    this.requireAdministrator(actor);
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const offset = (page - 1) * limit;

    const whereCondition = and(
      query.stationId
        ? eq(deviceCommands.stationId, query.stationId)
        : undefined,

      query.portId ? eq(deviceCommands.portId, query.portId) : undefined,

      query.status ? eq(deviceCommands.status, query.status) : undefined,

      query.commandType
        ? eq(deviceCommands.commandType, query.commandType)
        : undefined,
    );

    const [data, countResult] = await Promise.all([
      this.connection.db
        .select()
        .from(deviceCommands)
        .where(whereCondition)
        .orderBy(desc(deviceCommands.createdAt), desc(deviceCommands.id))
        .limit(limit)
        .offset(offset),

      this.connection.db
        .select({ total: count() })
        .from(deviceCommands)
        .where(whereCondition),
    ]);

    const total = countResult[0]?.total ?? 0;
    const totalPages = Math.ceil(total / limit);

    return {
      data,
      meta: {
        page,
        limit,
        total,
        totalPages,
        hasNextPage: page < totalPages,
        hasPreviousPage: page > 1,
      },
    };
  }

  // ==========================================
  // GET ONE COMMAND
  // ==========================================

  async findOne(id: string, actor: Pick<AuthenticatedUser, 'role'>) {
    this.requireAdministrator(actor);
    const [command] = await this.connection.db
      .select()
      .from(deviceCommands)
      .where(eq(deviceCommands.id, id))
      .limit(1);

    if (!command) {
      throw new NotFoundException('Device command not found');
    }

    return command;
  }

  // ==========================================
  // CANCEL COMMAND (only while PENDING)
  // ==========================================

  async cancel(id: string, actor: CommandActor) {
    this.requireAdministrator(actor);
    return this.connection.db.transaction(async (tx) => {
      const [command] = await tx
        .select()
        .from(deviceCommands)
        .where(eq(deviceCommands.id, id))
        .limit(1)
        .for('update');

      if (!command) {
        throw new NotFoundException('Device command not found');
      }

      // Idempotent
      if (command.status === 'CANCELLED') {
        return command;
      }

      if (command.status !== 'PENDING') {
        throw new ConflictException(
          `Only PENDING commands can be cancelled (current status: ${command.status})`,
        );
      }

      const [updated] = await tx
        .update(deviceCommands)
        .set({
          status: 'CANCELLED',
          completedAt: new Date(),
        })
        .where(eq(deviceCommands.id, id))
        .returning();

      await this.auditLogs.record(
        {
          userId: actor.userId,
          action: 'STATUS_CHANGE',
          entityType: 'device_command',
          entityId: id,
          oldValues: { status: command.status },
          newValues: { status: updated.status },
          ipAddress: actor.ip,
        },
        tx,
      );

      return updated;
    });
  }

  // ==========================================
  // DEVICE SIDE: POLL
  // Claims PENDING commands (-> SENT) and re-delivers
  // SENT commands that were never acknowledged.
  // The device de-duplicates by commandId.
  // ==========================================

  async poll(stationId: string, authenticatedStationId: string | undefined) {
    this.requireStation(stationId, authenticatedStationId);
    return this.connection.db.transaction(async (tx) => {
      const station = await this.lockStation(tx, stationId);
      await this.expireStale(tx, eq(deviceCommands.stationId, station.id));
      if (station.status !== 'ONLINE') return { commands: [] };

      const now = new Date();
      const findCandidates = (status: 'PENDING' | 'SENT') => {
        const query = tx.select().from(deviceCommands)
          .where(and(
            eq(deviceCommands.stationId, station.id),
            eq(deviceCommands.status, status),
            or(isNull(deviceCommands.expiresAt), gt(deviceCommands.expiresAt, now)),
          ))
          .orderBy(asc(deviceCommands.createdAt))
          .for('update', { skipLocked: true });
        return status === 'PENDING' ? query.limit(POLL_BATCH_SIZE) : query;
      };
      const sent = await findCandidates('SENT');
      const pending = await findCandidates('PENDING');
      const eligible: string[] = [];
      const claimedIds: string[] = [];
      for (const command of [...sent, ...pending]) {
        try {
          const bankId = await this.validateTarget(
            tx, station, command.commandType, command.portId,
          );
          if (bankId !== command.powerBankId) continue;
          await assertNoActiveDeviceCommand(tx, station.id, command.portId ?? undefined, command.id);
        } catch (error) {
          if (error instanceof ConflictException || error instanceof NotFoundException) continue;
          throw error;
        }
        eligible.push(command.id);
        if (command.status === 'PENDING') claimedIds.push(command.id);
      }
      if (eligible.length === 0) return { commands: [] };

      if (claimedIds.length > 0) {
        const dispatchTime = new Date();
        const claimed = await tx
          .update(deviceCommands)
          .set({ status: 'SENT', sentAt: dispatchTime })
          .where(and(
            inArray(deviceCommands.id, claimedIds),
            or(isNull(deviceCommands.expiresAt), gt(deviceCommands.expiresAt, dispatchTime)),
          ))
          .returning({ id: deviceCommands.id });

        await this.auditLogs.recordMany(
          claimed.map(({ id }) => ({
            userId: null,
            action: 'STATUS_CHANGE' as const,
            entityType: 'device_command',
            entityId: id,
            oldValues: { status: 'PENDING' },
            newValues: { status: 'SENT' },
          })),
          tx,
        );
      }

      // Everything the device should currently act on

      const commands = await tx
        .select({
          commandId: deviceCommands.commandId,
          commandType: deviceCommands.commandType,
          portId: deviceCommands.portId,
          portNumber: ports.portNumber,
          powerBankId: deviceCommands.powerBankId,
          deviceIdentifier: powerBanks.deviceIdentifier,
          payload: deviceCommands.payload,
          createdAt: deviceCommands.createdAt,
          expiresAt: deviceCommands.expiresAt,
        })
        .from(deviceCommands)
        .leftJoin(ports, eq(deviceCommands.portId, ports.id))
        .leftJoin(powerBanks, eq(deviceCommands.powerBankId, powerBanks.id))
        .where(and(
          eq(deviceCommands.stationId, station.id),
          eq(deviceCommands.status, 'SENT'),
          inArray(deviceCommands.id, eligible),
          or(isNull(deviceCommands.expiresAt), gt(deviceCommands.expiresAt, new Date())),
        ))
        .orderBy(asc(deviceCommands.createdAt));

      return { commands };
    });
  }

  // ==========================================
  // DEVICE SIDE: ACKNOWLEDGE
  // ==========================================

  async acknowledge(stationId: string, commandId: string, authenticatedStationId: string | undefined) {
    this.requireStation(stationId, authenticatedStationId);
    return this.connection.db.transaction(async (tx) => {
      const command = await this.lockCommandForStation(
        tx,
        stationId,
        commandId,
      );

      // Idempotent
      if (command.status === 'ACKNOWLEDGED') {
        return command;
      }

      if (command.status === 'PENDING') {
        throw new ConflictException(
          'Command has not been delivered to the device yet',
        );
      }

      if (command.status !== 'SENT') {
        throw new ConflictException(
          `Command cannot be acknowledged (current status: ${command.status})`,
        );
      }

      if (command.expiresAt && command.expiresAt.getTime() <= Date.now()) {
        throw new ConflictException('Command has expired');
      }

      const [updated] = await tx
        .update(deviceCommands)
        .set({
          status: 'ACKNOWLEDGED',
          acknowledgedAt: new Date(),
        })
        .where(eq(deviceCommands.id, command.id))
        .returning();

      await this.auditLogs.record(
        {
          userId: null,
          action: 'STATUS_CHANGE',
          entityType: 'device_command',
          entityId: command.id,
          oldValues: { status: command.status },
          newValues: { status: updated.status },
        },
        tx,
      );

      return updated;
    });
  }

  // ==========================================
  // DEVICE SIDE: REPORT RESULT
  // ==========================================

  async reportResult(
    stationId: string,
    commandId: string,
    dto: ReportCommandResultDto,
    authenticatedStationId: string | undefined,
  ) {
    this.requireStation(stationId, authenticatedStationId);
    const outcome: DeviceCommandStatus = dto.success ? 'SUCCEEDED' : 'FAILED';

    if (
      dto.response !== undefined &&
      Buffer.byteLength(JSON.stringify(dto.response)) > MAX_PAYLOAD_BYTES
    ) {
      throw new BadRequestException(
        `Response must not exceed ${MAX_PAYLOAD_BYTES} bytes`,
      );
    }

    return this.connection.db.transaction(async (tx) => {
      const command = await this.lockCommandForStation(
        tx,
        stationId,
        commandId,
      );

      // Idempotent: same outcome reported twice
      if (command.status === 'SUCCEEDED' || command.status === 'FAILED') {
        if (command.status === outcome) {
          return command;
        }

        throw new ConflictException(
          `Command already finished as ${command.status}`,
        );
      }

      if (command.status === 'CANCELLED') {
        throw new ConflictException('Command was cancelled');
      }
      if (command.status === 'PENDING' || !command.sentAt) {
        throw new ConflictException('Command has not been dispatched to the device');
      }

      const isLateResult = command.status === 'TIMED_OUT';
      const now = new Date();

      const [updated] = await tx
        .update(deviceCommands)
        .set({
          status: outcome,
          response: dto.response ?? null,
          acknowledgedAt: command.acknowledgedAt ?? now,
          completedAt: now,
        })
        .where(eq(deviceCommands.id, command.id))
        .returning();

      await this.auditLogs.record(
        {
          userId: null,
          action: 'STATUS_CHANGE',
          entityType: 'device_command',
          entityId: command.id,
          oldValues: { status: command.status },
          newValues: {
            status: updated.status,
            ...(isLateResult && { lateResult: true }),
          },
        },
        tx,
      );

      return updated;
    });
  }

  // ==========================================
  // SWEEPER: TIME OUT EXPIRED COMMANDS
  // ==========================================

  async expireStaleCommands(): Promise<number> {
    return this.connection.db.transaction(async (tx) => {
      const expired = await this.expireStale(tx);
      return expired.length;
    });
  }

  // ==========================================
  // INTERNAL HELPERS
  // ==========================================

  private requireAdministrator(actor: Pick<AuthenticatedUser, 'role'>) {
    if (actor?.role !== 'ADMIN' && actor?.role !== 'SUPER_ADMIN') {
      throw new ForbiddenException('Device commands require administrator permissions');
    }
  }

  private requireStation(requested: string, authenticated: string | undefined) {
    if (!authenticated) throw new UnauthorizedException('Station authentication required');
    if (authenticated.toLowerCase() !== requested.toLowerCase()) {
      throw new ForbiddenException('Station does not match the authenticated device');
    }
  }

  private async lockStation(tx: Tx, stationId: string) {
    const [station] = await tx.select().from(stations)
      .where(eq(stations.id, stationId)).for('no key update');
    if (!station) throw new NotFoundException('Station not found');
    return station;
  }

  private async validateTarget(
    tx: Tx,
    station: typeof stations.$inferSelect,
    commandType: DeviceCommandType,
    portId: string | null,
  ): Promise<string | null> {
    if (station.status !== 'ONLINE') {
      throw new ConflictException('Station must be ONLINE to receive commands');
    }
    await assertNoActiveMaintenance(tx, 'STATION', station.id);

    if (commandType === 'RESTART_STATION') {
      if (portId) throw new ConflictException('Restart must target the station');
      await assertInventoryUnreserved(tx, { stationId: station.id });
      const stationPorts = await tx.select().from(ports)
        .where(eq(ports.stationId, station.id)).orderBy(asc(ports.id)).for('no key update');
      for (const port of stationPorts) {
        if (port.status === 'MAINTENANCE') throw new ConflictException('Port is under maintenance');
        await assertNoActiveMaintenance(tx, 'PORT', port.id);
        const bank = await this.lockDockedBank(tx, port.id);
        if (bank) {
          if (bank.status !== 'AVAILABLE') throw new ConflictException('Docked bank is unavailable for restart');
          await assertNoActiveMaintenance(tx, 'POWER_BANK', bank.id);
          await assertInventoryUnreserved(tx, { bankId: bank.id });
        }
      }
      return null;
    }

    if (!portId) throw new ConflictException('Port command requires a port');
    const [port] = await tx.select().from(ports).where(
      and(eq(ports.id, portId), eq(ports.stationId, station.id)),
    ).for('no key update');
    if (!port) throw new NotFoundException('Port not found in this station');
    await assertNoActiveMaintenance(tx, 'PORT', port.id);
    await assertInventoryUnreserved(tx, { portId: port.id });
    const bank = await this.lockDockedBank(tx, port.id);

    switch (commandType) {
      case 'RELEASE_POWER_BANK':
        if (port.status !== 'OCCUPIED' || bank?.status !== 'AVAILABLE') {
          throw new ConflictException('Release requires an occupied port with an available bank');
        }
        await assertNoActiveMaintenance(tx, 'POWER_BANK', bank.id);
        await assertInventoryUnreserved(tx, { bankId: bank.id });
        return bank.id;
      case 'LOCK_PORT':
        if (port.status !== 'EMPTY' || bank) {
          throw new ConflictException('Only an empty port can be locked manually');
        }
        return null;
      case 'UNLOCK_PORT':
        if (port.status !== 'EMPTY' || bank) {
          throw new ConflictException('Manual unlock is only allowed for an empty port');
        }
        return null;
      case 'STOP_CHARGING':
        // Port occupancy does not establish that the hardware is charging.
        throw new ConflictException('Charging state cannot be verified');
      default:
        throw new ConflictException('Unsupported queued device command');
    }
  }

  private async lockDockedBank(tx: Tx, portId: string) {
    const [docked] = await tx.select({ id: powerBanks.id }).from(powerBanks)
      .where(eq(powerBanks.currentPortId, portId));
    if (!docked) return undefined;

    // Inventory moves lock the bank before the station. Skip a competing
    // bank lock while holding the station rather than reversing that wait.
    const [bank] = await tx.select({ id: powerBanks.id, status: powerBanks.status })
      .from(powerBanks).where(and(eq(powerBanks.id, docked.id), eq(powerBanks.currentPortId, portId)))
      .for('no key update', { skipLocked: true });
    if (!bank) throw new ConflictException('Docked bank is busy');
    return bank;
  }

  private async lockCommandForStation(
    tx: Tx,
    stationId: string,
    commandId: string,
  ) {
    const [command] = await tx
      .select()
      .from(deviceCommands)
      .where(
        and(
          eq(deviceCommands.commandId, commandId),
          eq(deviceCommands.stationId, stationId),
        ),
      )
      .limit(1)
      .for('update');

    if (!command) {
      throw new NotFoundException('Device command not found for this station');
    }

    return command;
  }

  // Marks active commands whose TTL elapsed as TIMED_OUT
  // and audits each transition. Skips rows locked by other
  // transactions so it never blocks live traffic.
  private async expireStale(tx: Tx, scope?: SQL) {
    const now = new Date();

    const stale = await tx
      .select({
        id: deviceCommands.id,
        status: deviceCommands.status,
      })
      .from(deviceCommands)
      .where(
        and(
          inArray(deviceCommands.status, ACTIVE_STATUSES),
          lte(deviceCommands.expiresAt, now),
          scope,
        ),
      )
      .for('update', { skipLocked: true });

    if (stale.length === 0) {
      return [];
    }

    await tx
      .update(deviceCommands)
      .set({ status: 'TIMED_OUT', completedAt: now })
      .where(
        inArray(
          deviceCommands.id,
          stale.map((row) => row.id),
        ),
      );

    await this.auditLogs.recordMany(
      stale.map((row) => ({
        userId: null,
        action: 'STATUS_CHANGE' as const,
        entityType: 'device_command',
        entityId: row.id,
        oldValues: { status: row.status },
        newValues: {
          status: 'TIMED_OUT',
          reason: 'EXPIRED',
        },
      })),
      tx,
    );

    return stale;
  }
}
