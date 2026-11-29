import { Module } from '@nestjs/common';

import { DeviceCommandsController } from './device-commands.controller.js';
import { DeviceGatewayController } from './device-gateway.controller.js';
import { DeviceCommandsService } from './device-commands.service.js';
import { DeviceCommandsSweeper } from './device-commands.sweeper.js';
import { DeviceApiKeyGuard } from './guards/device-api-key.guard.js';
import { StationDeviceCredentialsController } from './station-device-credentials.controller.js';
import { StationDeviceCredentialsService } from './station-device-credentials.service.js';

@Module({
  controllers: [
    DeviceCommandsController,
    DeviceGatewayController,
    StationDeviceCredentialsController,
  ],
  providers: [
    DeviceCommandsService,
    DeviceCommandsSweeper,
    DeviceApiKeyGuard,
    StationDeviceCredentialsService,
  ],
  // Exported so the rentals flow can issue commands
  exports: [DeviceCommandsService],
})
export class DeviceCommandsModule {}
