
import {
  Body,
  Controller,
  Get,
  Post,
  Patch,
  Param,
  ParseUUIDPipe,
  Query,
  UseGuards,
} from '@nestjs/common';

import { StationsService } from './stations.service.js';

import { CreateStationDto } from './dto/create-station.dto.js';
import { UpdateStationDto } from './dto/update-station.dto.js';
import { FindStationsQueryDto } from './dto/find-stations-query.dto.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';

@Controller('stations')
export class StationsController {
  constructor(
    private readonly stationsService: StationsService,
  ) {}

  // POST /stations
  @Post()
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  create(@Body() dto: CreateStationDto) {
    return this.stationsService.create(dto);
  }

  // GET /stations
  @Get()
  findAll(
    @Query() query: FindStationsQueryDto,
  ) {
    return this.stationsService.findAll(query);
  }

  // GET /stations/:id
  @Get(':id')
  findOne(
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.stationsService.findOne(id);
  }

  // PATCH /stations/:id
  @Patch(':id')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('ADMIN')
  update(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateStationDto,
  ) {
    return this.stationsService.update(id, dto);
  }
}
