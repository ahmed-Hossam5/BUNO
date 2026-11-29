
import {
  Body,
  Controller,
  Get,
  Patch,
  Post,
  Param,
  ParseUUIDPipe,
  UseGuards,
} from '@nestjs/common';

import { PowerBanksService } from './power-banks.service.js';

import { CreatePowerBankDto } from './dto/create-power-bank.dto.js';
import { PlacePowerBankDto } from './dto/place-power-bank.dto.js';
import { RelocatePowerBankDto } from './dto/relocate-power-bank.dto.js';
import { ClientIp } from '../audit-logs/decorators/client-ip.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import type { AuthenticatedUser } from '../auth/strategies/jwt.strategy.js';

@Controller()
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN', 'TECHNICIAN')
export class PowerBanksController {
  constructor(
    private readonly powerBanksService: PowerBanksService,
  ) {}

  // ==========================================
  // POST /power-banks
  // Create Power Bank
  // ==========================================

  @Post('power-banks')
  @Roles('ADMIN')
  create(
    @Body() dto: CreatePowerBankDto,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.powerBanksService.create(dto, { userId: user.userId, ip });
  }

  // ==========================================
  // GET /power-banks
  // Get All Power Banks
  // ==========================================

  @Get('power-banks')
  findAll() {
    return this.powerBanksService.findAll();
  }

  // ==========================================
  // GET /power-banks/:id/movements
  // Get Power Bank Movement History
  // ==========================================

  @Get('power-banks/:id/movements')
  findMovements(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.powerBanksService.findMovements(id);
  }

  // ==========================================
  // PATCH /power-banks/:id/place
  // Initial Placement
  // ==========================================

  @Patch('power-banks/:id/place')
  @Roles('ADMIN')
  place(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: PlacePowerBankDto,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.powerBanksService.place(id, dto, { userId: user.userId, ip });
  }

  @Patch('power-banks/:id/relocate')
  @Roles('ADMIN')
  relocate(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: RelocatePowerBankDto,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.powerBanksService.relocate(id, dto, { userId: user.userId, ip });
  }

  // ==========================================
  // GET /power-banks/:id
  // Get Power Bank By ID
  // ==========================================

  @Get('power-banks/:id')
  findOne(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.powerBanksService.findOne(id);
  }

  // ==========================================
  // GET /stations/:stationId/power-banks
  // Get Power Banks By Station
  // ==========================================

  @Get('stations/:stationId/power-banks')
  findByStation(
    @Param('stationId', ParseUUIDPipe)
    stationId: string,
  ) {
    return this.powerBanksService.findByStation(stationId);
  }
}
