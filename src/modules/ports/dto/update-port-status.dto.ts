
import { IsIn } from 'class-validator';

export const MANUAL_PORT_STATUSES = ['EMPTY', 'DISABLED'] as const;

export class UpdatePortStatusDto {
  @IsIn(MANUAL_PORT_STATUSES, {
    message: `Status must be one of: ${MANUAL_PORT_STATUSES.join(', ')}`,
  })
  status!: (typeof MANUAL_PORT_STATUSES)[number];
}
