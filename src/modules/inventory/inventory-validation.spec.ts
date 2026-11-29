import { BadRequestException, ValidationPipe } from '@nestjs/common';
import type { Type } from '@nestjs/common';
import { randomUUID } from 'node:crypto';

import { UpdatePortStatusDto } from '../ports/dto/update-port-status.dto.js';
import { RelocatePowerBankDto } from '../power-banks/dto/relocate-power-bank.dto.js';
import { UpdateStationDto } from '../stations/dto/update-station.dto.js';

const pipe = new ValidationPipe({
  transform: true,
  whitelist: true,
  forbidNonWhitelisted: true,
});
const validate = (metatype: Type<unknown>, input: object) =>
  pipe.transform(input, { type: 'body', metatype });

describe('Inventory validation', () => {
  it('trims station updates before validation', async () => {
    await expect(
      validate(UpdateStationDto, { name: '  Lobby  ', stationCode: ' L1 ' }),
    ).resolves.toMatchObject({ name: 'Lobby', stationCode: 'L1' });
  });

  it.each([
    { name: '   ' },
    { stationCode: '\t' },
    { name: null },
    { status: 'ONLINE' },
  ])('rejects an invalid station update', async (input) => {
    await expect(validate(UpdateStationDto, input)).rejects.toBeInstanceOf(
      BadRequestException,
    );
  });

  it.each(['EMPTY', 'DISABLED'])(
    'accepts manual port status %s',
    async (status) => {
      await expect(
        validate(UpdatePortStatusDto, { status }),
      ).resolves.toMatchObject({ status });
    },
  );

  it.each(['OCCUPIED', 'MAINTENANCE'])(
    'rejects derived port status %s',
    async (status) => {
      await expect(
        validate(UpdatePortStatusDto, { status }),
      ).rejects.toBeInstanceOf(BadRequestException);
    },
  );

  it('requires an explicit source for relocation and accepts null for stock', async () => {
    const toPortId = randomUUID();
    await expect(
      validate(RelocatePowerBankDto, { toPortId }),
    ).rejects.toBeInstanceOf(BadRequestException);
    await expect(
      validate(RelocatePowerBankDto, { fromPortId: null, toPortId }),
    ).resolves.toMatchObject({ fromPortId: null, toPortId });
  });
});
