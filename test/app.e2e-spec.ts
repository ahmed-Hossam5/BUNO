import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { Test } from '@nestjs/testing';
import type { INestApplication } from '@nestjs/common';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { vi } from 'vitest';
import { FIREBASE_MESSAGING } from '../src/modules/notifications/firebase/firebase-admin.provider.js';

describe('AppController (e2e)', () => {
  let app: INestApplication<App> | undefined;

  beforeEach(async () => {
    vi.stubEnv('JWT_ACCESS_SECRET', randomBytes(32).toString('hex'));
    const { AppModule } = await import('../src/app.module.js');

    const moduleFixture = await Test.createTestingModule({
      imports: [AppModule],
    })
      .overrideProvider(FIREBASE_MESSAGING)
      .useValue({
        send: vi.fn().mockResolvedValue('test-message-id'),
        sendEach: vi.fn().mockResolvedValue({
          responses: [],
          successCount: 0,
          failureCount: 0,
        }),
      })
      .compile();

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

  afterEach(async () => {
    try {
      await app?.close();
    } finally {
      app = undefined;
      vi.unstubAllEnvs();
    }
  });
});
