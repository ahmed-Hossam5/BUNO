
import {
  BadRequestException,
  ConflictException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import {
  and,
  asc,
  count,
  eq,
  ilike,
} from 'drizzle-orm';

import { FindStationsQueryDto } from './dto/find-stations-query.dto.js';
import { DATABASE_CONNECTION } from '../../database/database.constants.js';
import { isUniqueViolation } from '../../database/database-errors.js';
import type { databaseProvider } from '../../database/database.provider.js';

import { stations } from '../../database/schema/stations.schema.js';
import { ports } from '../../database/schema/ports.schema.js';

import { AuditLogsService } from '../audit-logs/audit-logs.service.js';
import type { InventoryActor } from '../inventory/inventory-state.js';
import { CreateStationDto } from './dto/create-station.dto.js';
import { UpdateStationDto } from './dto/update-station.dto.js';

const stationDiscoveryFields = {
  id: stations.id,
  name: stations.name,
  status: stations.status,
};

type DatabaseConnection = Awaited<
  ReturnType<typeof databaseProvider.useFactory>
>;

@Injectable()
export class StationsService {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: DatabaseConnection,
    private readonly auditLogs: AuditLogsService,
  ) {}

  // Create a station with its ports
  async create(dto: CreateStationDto, actor: InventoryActor) {
    const stationCode = dto.stationCode.trim();
    const name = dto.name.trim();
    if (!stationCode || !name) {
      throw new BadRequestException('Station code and name must not be blank');
    }
    try {
      return await this.connection.db.transaction(async (tx) => {
        // 1. Create station
        const [station] = await tx
          .insert(stations)
          .values({
            stationCode,
            name,
            totalPorts: dto.totalPorts ?? 4,
          })
          .returning();

        // 2. Prepare ports
        const portValues = Array.from(
          { length: station.totalPorts },
          (_, index) => ({
            stationId: station.id,
            portNumber: index + 1,
          }),
        );

        // 3. Create all ports
        const createdPorts = await tx
          .insert(ports)
          .values(portValues)
          .returning();

        const result = { ...station, ports: createdPorts };
        await this.auditLogs.record({
          userId: actor.userId,
          action: 'CREATE',
          entityType: 'station',
          entityId: station.id,
          newValues: result,
          ipAddress: actor.ip,
        }, tx);
        return result;
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'A station with this station code already exists',
        );
      }

      throw error;
    }
  }

  // Public station discovery with pagination and filtering.
  async findAll(query: FindStationsQueryDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 10;

    const offset = (page - 1) * limit;

    const search = query.search?.trim();

    // Build filters
    const whereCondition = and(
      search ? ilike(stations.name, `%${search}%`) : undefined,

      query.status
        ? eq(stations.status, query.status)
        : undefined,
    );

    // Fetch data and total count
    const [data, countResult] = await Promise.all([
      this.connection.db
        .select(stationDiscoveryFields)
        .from(stations)
        .where(whereCondition)
        .orderBy(
                asc(stations.createdAt),
                asc(stations.id),
                )
        .limit(limit)
        .offset(offset),

      this.connection.db
        .select({
          total: count(),
        })
        .from(stations)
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


  async findOne(id: string) {
    const [station] = await this.connection.db
      .select(stationDiscoveryFields)
      .from(stations)
      .where(eq(stations.id, id))
      .limit(1);
    if (!station) throw new NotFoundException('Station not found');
    return station;
  }

  async update(id: string, dto: UpdateStationDto, actor: InventoryActor) {
    const stationCode = dto.stationCode?.trim();
    const name = dto.name?.trim();
    if (stationCode === undefined && name === undefined) {
      throw new BadRequestException('At least one field must be provided');
    }
    if (stationCode === '' || name === '') {
      throw new BadRequestException('Station code and name must not be blank');
    }

    try {
      return await this.connection.db.transaction(async (tx) => {
        const [station] = await tx.select().from(stations)
          .where(eq(stations.id, id)).for('no key update');
        if (!station) throw new NotFoundException('Station not found');

        const [updatedStation] = await tx.update(stations)
          .set({ stationCode, name, updatedAt: new Date() })
          .where(eq(stations.id, id))
          .returning();

        await this.auditLogs.record({
          userId: actor.userId,
          action: 'UPDATE',
          entityType: 'station',
          entityId: station.id,
          oldValues: { stationCode: station.stationCode, name: station.name },
          newValues: { stationCode: updatedStation.stationCode, name: updatedStation.name },
          ipAddress: actor.ip,
        }, tx);
        return updatedStation;
      });
    } catch (error) {
      if (isUniqueViolation(error)) {
        throw new ConflictException(
          'A station with this station code already exists',
        );
      }

      throw error;
    }
  }
}
