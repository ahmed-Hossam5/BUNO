
import {
  Body,
  Controller,
  Get,
  Patch,
  Param,
  ParseUUIDPipe,
  UseGuards,
} from '@nestjs/common';

import { PortsService } from './ports.service.js';
import { UpdatePortStatusDto } from './dto/update-port-status.dto.js';
import { ClientIp } from '../audit-logs/decorators/client-ip.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import type { AuthenticatedUser } from '../auth/strategies/jwt.strategy.js';

@Controller()
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN', 'TECHNICIAN')
export class PortsController {
  constructor(
    private readonly portsService: PortsService,
  ) {}

  // GET /ports
  @Get('ports')
  findAll() {
    return this.portsService.findAll();
  }

  // GET /ports/:id
  @Get('ports/:id')
  findOne(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.portsService.findOne(id);
  }

  // GET /stations/:stationId/ports
  @Get('stations/:stationId/ports')
  findByStation(
    @Param('stationId', ParseUUIDPipe) stationId: string,
  ) {
    return this.portsService.findByStation(stationId);
  }

  // PATCH /ports/:id/status
  @Patch('ports/:id/status')
  @Roles('ADMIN')
  updateStatus(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdatePortStatusDto,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.portsService.updateStatus(id, dto, { userId: user.userId, ip });
  }
}
