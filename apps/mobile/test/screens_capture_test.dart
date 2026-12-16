@Tags(['capture'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:buno/app_routes.dart';
import 'package:buno/data/home_debug.dart';
import 'package:buno/data/buno_demo.dart';
import 'package:buno/data/mock_first_run.dart';
import 'package:buno/data/mock_rental.dart';
import 'package:buno/data/mock_settings.dart';
import 'package:buno/data/mock_station_info.dart';
import 'package:buno/data/mock_topup.dart';
import 'package:buno/data/mock_wallet.dart';
import 'package:buno/data/notification_store.dart';
import 'package:buno/data/user_location.dart';
import 'package:buno/l10n/buno_locale.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/topup/transfer_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'home_screen_test.dart' show loadBunoFonts;
import 'reduced_motion.dart';

// Run from apps/mobile with:
// flutter test --run-skipped --tags capture test/screens_capture_test.dart
// The app's SVG and Lottie widgets load their bundled assets while pumping.
const _scenes = <(String, String)>[
  ('01_splash', AppRoutes.splash),
  ('02_onboarding', AppRoutes.onboarding),
  ('03_home', AppRoutes.home),
  ('04_home_low_battery', AppRoutes.home),
  ('05_home_active', AppRoutes.home),
  ('06_map', AppRoutes.map),
  ('07_station', AppRoutes.station),
  ('08_confirm', AppRoutes.confirm),
  ('09_verifying', AppRoutes.verifying),
  ('10_unlocking', AppRoutes.unlocking),
  ('11_active_rental', AppRoutes.rental),
  ('12_return', AppRoutes.returnUnit),
  ('13_return_done', AppRoutes.returnDone),
  ('14_receipt', AppRoutes.receipt),
  ('15_wallet', AppRoutes.wallet),
  ('16_wallet_history', AppRoutes.walletHistory),
  ('17_topup_amount', AppRoutes.topup),
  ('18_transfer', AppRoutes.topupTransfer),
  ('19_topup_pending', AppRoutes.topupPending),
  ('20_topup_done', AppRoutes.topupDone),
  ('21_profile', AppRoutes.profile),
  ('22_settings', AppRoutes.settings),
  ('23_notifications', AppRoutes.notifications),
  ('24_scan', AppRoutes.scan),
  ('25_empty_wallet', AppRoutes.wallet),
  ('26_offline', AppRoutes.offline),
];

// A small drawn receipt fixture so the picked-photo preview is visible.
final _receiptPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAADwAAABaCAIAAABrM6JiAAAA4UlEQVR42u3bsQnCQBgG0Iu4hI2dzmAj2NjYCQ7iKA4i2NnYCDbOoJ2NnYgT2CuceMbkou/rUgQe4bv/LoEU19slNC2t0MBAQ0fSfrje7LYZKsfDUQwdQphNplmJl+uVTkNDQ9tcoun0upWBzseTekBbiKmLw5OGhoaGhv79HfH5Jb7EJHyxUI+s6pHbNyf1gDby1MPIUw9oI089jDxoaGho6P87eyTsZerh7KEe0Eaeehh56gENDf3lkfdJ+vv5u7ccBgv1gLYQS83LVaUe0NDQdY68it+9E1L4MRgauv7cATiILHeSmPjjAAAAAElFTkSuQmCC',
);

Future<void> _prepareRental(
  WidgetTester tester, {
  bool released = false,
  bool returned = false,
}) async {
  final station = mockStations.first;
  final unlocking = rentalSession.unlock(station, station.bestBayIndex!);
  await tester.pump(rentalSession.unlockDelay);
  await unlocking;
  if (released) return;
  rentalSession.confirmPickup();
  if (returned) {
    final dropoff = mockStations[3];
    rentalSession.returnTo(dropoff, dropoff.firstEmptyBay!);
    rentalSession.finish();
  }
}

Future<void> _openScene(
  WidgetTester tester,
  String name,
  String route,
  Key boundaryKey,
) async {
  if (name == '04_home_low_battery') useFakeBattery(level: 12);
  if (name == '25_empty_wallet') walletStore.debugEmpty();
  if (name == '10_unlocking') {
    await _prepareRental(tester, released: true);
  } else if (name == '05_home_active' ||
      name == '11_active_rental' ||
      name == '12_return') {
    await _prepareRental(tester);
  } else if (name == '13_return_done' || name == '14_receipt') {
    await _prepareRental(tester, returned: true);
  }

  // Station needs its printed code, and transfer needs an injected picker.
  final initialRoute = name == '07_station' || name == '18_transfer'
      ? AppRoutes.home
      : route;
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundaryKey,
      child: BunoApp(key: UniqueKey(), initialRoute: initialRoute),
    ),
  );

  if (name == '01_splash' || name == '09_verifying' || name == '10_unlocking') {
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 50));
    return;
  }

  await tester.pumpAndSettle();
  if (name == '07_station') {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .pushNamed(AppRoutes.station, arguments: 'BUN-01');
    await tester.pumpAndSettle();
  } else if (name == '18_transfer') {
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => TransferScreen(
              request: const TopupRequest(
                amount: 100,
                method: TopupMethod.vodafoneCash,
              ),
              pickReceipt: (_) async => XFile.fromData(
                _receiptPng,
                name: 'receipt.png',
                mimeType: 'image/png',
              ),
            ),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(
      find.text(tr('ارفع صورة الإيصال', 'Upload the receipt photo')).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(tr('من الصور', 'From photos')).last);
    await tester.pumpAndSettle();
  }
  await tester.pump();
}

Future<void> _savePng(
  WidgetTester tester,
  Key boundaryKey,
  String name,
  String language,
) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  expect(boundary.size, const Size(390, 844));
  final png = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  });
  final folder = Directory('build/screens')..createSync(recursive: true);
  final file = File('${folder.path}/${name}_$language.png');
  file.writeAsBytesSync(png!);
  // ignore: avoid_print
  print('CAPTURED ${file.absolute.path}');
}

void main() {
  setUpAll(loadBunoFonts);
  setUp(() {
    BunoDemo.showControls.value = false;
    useFakeBattery(level: 80);
    useReducedMotion();
    useFakeScanCamera();
    stationClock = () => DateTime(2026, 11, 9, 12);
    MockFirstRun.reset();
    MockSettings.reset();
    HomeDebug.reset();
    UserLocation.shared.debugOverride();
    walletStore.debugReset();
    NotificationStore.shared.debugReset();
  });

  for (final (locale, language) in [
    (BunoLocale.arabic, 'ar'),
    (BunoLocale.english, 'en'),
  ]) {
    for (final (name, route) in _scenes) {
      testWidgets('capture $name $language', (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        BunoLocale.current.value = locale;
        final bays = [for (final s in mockStations) List<int?>.of(s.bays)];
        final units = [
          for (final s in mockStations) List<UnitTag?>.of(s.units),
        ];
        final balance = rentalSession.balance;
        final history = rentalSession.history;
        final boundaryKey = UniqueKey();

        await _openScene(tester, name, route, boundaryKey);
        expect(tester.takeException(), isNull);
        await _savePng(tester, boundaryKey, name, language);
        await tester.pumpWidget(const SizedBox.shrink());

        if (rentalSession.state == RentalState.active) {
          final dropoff = mockStations[3];
          rentalSession.returnTo(dropoff, dropoff.firstEmptyBay!);
          rentalSession.finish();
        }
        rentalSession.reset();
        rentalSession.setBalance(balance);
        rentalSession.debugSetHistory(history);
        for (final (i, station) in mockStations.indexed) {
          station.bays.setAll(0, bays[i]);
          station.units.setAll(0, units[i]);
        }
        walletStore.debugReset();
        BunoLocale.reset();
        stationClock = DateTime.now;
      });
    }
  }
}
