
import {
  Controller,
  Get,
  Inject,
  ServiceUnavailableException,
} from '@nestjs/common';
import { sql } from 'drizzle-orm';
import { DATABASE_CONNECTION } from './database.constants.js';
@Controller('database')
export class DatabaseController {
  constructor(
    @Inject(DATABASE_CONNECTION)
    private readonly connection: {
      db: ReturnType<typeof import('drizzle-orm/node-postgres').drizzle>;
    },
  ) {}

  @Get('health')
  async checkConnection() {
    try {
      await this.connection.db.execute(sql`SELECT 1`);

      return {
        status: 'connected',
      };
    } catch {
      throw new ServiceUnavailableException(
        'Database connection failed',
      );
    }
  }
}
