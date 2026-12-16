
import { NestFactory } from '@nestjs/core';
import { ValidationPipe } from '@nestjs/common';
import type { NestExpressApplication } from '@nestjs/platform-express';

import { AppModule, ObserveInstrument } from './app.module.js';

async function bootstrap() {
  const observeEnabled = Boolean(
    process.env.OBSERVE_APP_KEY && process.env.OBSERVE_APP_SECRET,
  );

  const app = await NestFactory.create<NestExpressApplication>(
    AppModule,
    observeEnabled ? { instrument: ObserveInstrument } : undefined,
  );

  // Trust the first reverse proxy (Nginx / Cloudflare / Railway / Render)
  // so req.ip reflects the real client IP for rate limiting & audit logs.
  app.set('trust proxy', 1);

  const corsOrigins = process.env.CORS_ORIGIN?.split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  if (corsOrigins && corsOrigins.length > 0) {
    app.enableCors({
      origin: corsOrigins.includes('*') ? true : corsOrigins,
      credentials: true,
    });
  }

  app.enableShutdownHooks();

  // Global Validation
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  await app.listen(process.env.PORT ?? 3000);
}

await bootstrap();
