import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { isUUID } from 'class-validator';

import { StationDeviceCredentialsService } from '../station-device-credentials.service.js';

export interface StationRequest {
  headers: Record<string, string | string[] | undefined>;
  params: { stationId?: string };
  authenticatedStationId?: string;
}

@Injectable()
export class DeviceApiKeyGuard implements CanActivate {
  constructor(private readonly credentials: StationDeviceCredentialsService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const request = context
      .switchToHttp()
      .getRequest<StationRequest>();
    const key = request.headers['x-device-key'];
    const stationId = request.params.stationId;

    if (
      typeof key !== 'string' ||
      !stationId ||
      !isUUID(stationId) ||
      !(await this.credentials.authenticate(stationId, key))
    ) {
      throw new UnauthorizedException('Invalid device credentials');
    }

    request.authenticatedStationId = stationId.toLowerCase();
    return true;
  }
}
