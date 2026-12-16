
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
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';

@Controller()
export class PortsController {
  constructor(
    private readonly portsService: PortsService,
  ) {}

  // GET /ports
  @Get('ports')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'TECHNICIAN')
  findAll() {
    return this.portsService.findAll();
  }

  // GET /ports/:id
  @Get('ports/:id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'TECHNICIAN')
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
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN', 'TECHNICIAN')
  updateStatus(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdatePortStatusDto,
  ) {
    return this.portsService.updateStatus(id, dto);
  }
}
