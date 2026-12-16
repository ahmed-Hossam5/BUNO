import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { Test } from '@nestjs/testing';
import type { INestApplication } from '@nestjs/common';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { vi } from 'vitest';

describe('AppController (e2e)', () => {
  let app: INestApplication<App> | undefined;

  beforeEach(async () => {
    vi.stubEnv('JWT_ACCESS_SECRET', randomBytes(32).toString('hex'));
    vi.stubEnv('FIREBASE_PROJECT_ID', '');
    vi.stubEnv('GOOGLE_APPLICATION_CREDENTIALS', '');
    const { AppModule } = await import('../src/app.module.js');

    // Boots without Firebase configured (push notifications disabled gracefully).
    const moduleFixture = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleFixture.createNestApplication();
    await app.init();
  });

  it('/ (GET)', () => {
    assert.ok(app);
    return request(app.getHttpServer())
      .get('/')
      .expect(200)
      .expect('Hello World!');
  });

  it('/database/health (GET) does not expose database version', async () => {
    assert.ok(app);
    const res = await request(app.getHttpServer())
      .get('/database/health')
      .expect(200);
    assert.deepEqual(res.body, { status: 'connected' });
  });

  afterEach(async () => {
    try {
      await app?.close();
    } finally {
      app = undefined;
      vi.unstubAllEnvs();
    }
  });
});
