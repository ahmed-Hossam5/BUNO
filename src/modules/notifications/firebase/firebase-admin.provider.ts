
import {
  Logger,
  Provider,
} from '@nestjs/common';

import { ConfigService } from '@nestjs/config';

import { existsSync } from 'node:fs';

import {
  applicationDefault,
  getApps,
  initializeApp,
} from 'firebase-admin/app';

import {
  getMessaging,
  type Messaging,
} from 'firebase-admin/messaging';

// ==========================================
// FIREBASE MESSAGING INJECTION TOKEN
// ==========================================

export const FIREBASE_MESSAGING = 'FIREBASE_MESSAGING';

const logger = new Logger('FirebaseAdminProvider');

// ==========================================
// FIREBASE ADMIN PROVIDER
// ==========================================

export const firebaseMessagingProvider: Provider = {
  provide: FIREBASE_MESSAGING,

  inject: [ConfigService],

  useFactory: (
    configService: ConfigService,
  ): Messaging | null => {
    const projectId = configService.get<string>(
      'FIREBASE_PROJECT_ID',
    );

    const credentialsPath = configService.get<string>(
      'GOOGLE_APPLICATION_CREDENTIALS',
    );

    if (!projectId || !credentialsPath) {
      logger.warn(
        'Firebase is not configured (missing FIREBASE_PROJECT_ID or GOOGLE_APPLICATION_CREDENTIALS). Push notifications are disabled.',
      );
      return null;
    }

    if (!existsSync(credentialsPath)) {
      logger.warn(
        `Firebase service account file not found at "${credentialsPath}". Push notifications are disabled.`,
      );
      return null;
    }

    // Reuse Existing Firebase App

    const existingApp = getApps().find(
      (app) => app.name === 'buno-notifications',
    );

    const firebaseApp =
      existingApp ??
      initializeApp(
        {
          credential: applicationDefault(),
          projectId,
        },
        'buno-notifications',
      );

    // Return Firebase Cloud Messaging

    return getMessaging(firebaseApp);
  },
};
