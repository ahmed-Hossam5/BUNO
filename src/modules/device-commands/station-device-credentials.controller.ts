import {
  Controller,
  Delete,
  Header,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  UseGuards,
} from '@nestjs/common';

import { ClientIp } from '../audit-logs/decorators/client-ip.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import type { AuthenticatedUser } from '../auth/strategies/jwt.strategy.js';
import { StationDeviceCredentialsService } from './station-device-credentials.service.js';

@Controller('stations/:stationId/device-credential')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN')
export class StationDeviceCredentialsController {
  constructor(private readonly credentials: StationDeviceCredentialsService) {}

  @Post()
  @Header('Cache-Control', 'no-store')
  issue(
    @Param('stationId', ParseUUIDPipe) stationId: string,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.credentials.issue(stationId, { userId: user.userId, ip });
  }

  @Delete()
  @HttpCode(204)
  revoke(
    @Param('stationId', ParseUUIDPipe) stationId: string,
    @CurrentUser() user: AuthenticatedUser,
    @ClientIp() ip: string | null,
  ) {
    return this.credentials.revoke(stationId, { userId: user.userId, ip });
  }
}
