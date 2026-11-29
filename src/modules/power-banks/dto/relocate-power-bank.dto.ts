import { IsUUID, ValidateIf } from 'class-validator';

export class RelocatePowerBankDto {
  // Null explicitly identifies an undocked bank in stock.
  @ValidateIf((_, value) => value !== null)
  @IsUUID()
  fromPortId!: string | null;

  @IsUUID()
  toPortId!: string;
}
