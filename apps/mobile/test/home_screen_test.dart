import 'package:buno/data/mock_rental.dart';
import 'package:buno/data/phone_battery.dart';
import 'package:buno/screens/home/home_screen.dart';
import 'package:buno/screens/home/mock_map.dart';
import 'package:buno/screens/rental/return_screen.dart';
import 'package:buno/screens/reserve/reserve_screen.dart';
import 'package:buno/screens/stations/stations_screen.dart';
import 'package:buno/theme/buno_tokens.dart';
import 'package:buno/widgets/buno_charge_ring.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/scan/scan_screen.dart';
import 'package:buno/screens/wallet/wallet_screen.dart';
import 'package:buno/widgets/buno_bottom_nav.dart';
import 'package:buno/widgets/buno_buttons.dart';
import 'package:buno/widgets/buno_logo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'reduced_motion.dart';

Future<void> loadBunoFonts() async {
  final families = {
    'Sora': ['Sora-Regular', 'Sora-SemiBold', 'Sora-Bold'],
    'ReadexPro': [
      'ReadexPro-Regular',
      'ReadexPro-Medium',
      'ReadexPro-SemiBold',
      'ReadexPro-Bold',
    ],
  };
  for (final e in families.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await loader.load();
  }
}

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const BunoApp());
  await tester.pumpAndSettle();
}

/// Sets up the battery (and, for [HomeMode.buno], a running rental picked
/// up at 31% and now charging at 47%) before home is pumped.
Future<void> _enter(WidgetTester tester, HomeMode mode) async {
  useFakeBattery(level: mode == HomeMode.low ? 12 : 80);
  if (mode != HomeMode.buno) return;
  PhoneBattery.debugOverride.value = BatteryDebug.percent31;
  final unlocking = rentalSession.unlock(
    mockStations.first,
    mockStations.first.bestBayIndex!,
  );
  await tester.pump(rentalSession.unlockDelay);
  await unlocking;
  rentalSession.confirmPickup();
  PhoneBattery.debugOverride.value = BatteryDebug.charging;
}

/// Puts the unit back so later tests start idle with the same bays.
Future<void> _leaveRental(WidgetTester tester) async {
  PhoneBattery.debugOverride.value = BatteryDebug.real;
  if (rentalSession.state != RentalState.active) return;
  await tester.pumpWidget(const SizedBox());
  final st = rentalSession.station!, bay = rentalSession.bayIndex!;
  rentalSession
    ..returnTo(st, bay)
    ..finish()
    ..reset();
}

Color _ringColor(WidgetTester tester) =>
    tester.widget<BunoChargeRing>(find.byType(BunoChargeRing)).color;

void main() {
  setUpAll(loadBunoFonts);
  setUp(useFakeBattery);
  setUp(useReducedMotion);
  setUp(useFakeScanCamera);

  // Reference frame first, then small/large phones.
  const sizes = [
    Size(390, 844), // iPhone 12-15 (the Brand Board frame)
    Size(375, 667), // iPhone SE
    Size(360, 640), // small Android
    Size(320, 568), // smallest supported width
    Size(430, 932), // iPhone Pro Max
    Size(412, 915), // Pixel
  ];

  for (final mode in HomeMode.values) {
    for (final size in sizes) {
      testWidgets(
        '${mode.name}: no overflow and RTL at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          await _enter(tester, mode);
          await _pumpAt(tester, size);
          expect(tester.takeException(), isNull);

          final ctx = tester.element(find.byType(BunoPrimaryButton));
          expect(Directionality.of(ctx), TextDirection.rtl);

          // RTL mirrors the header: logo on the right, profile on the left.
          final logo = tester.getCenter(find.byType(BunoLogo));
          final profile = tester.getCenter(
            find.bySemanticsLabel('حسابي').first,
          );
          expect(logo.dx, greaterThan(size.width / 2));
          expect(profile.dx, lessThan(size.width / 2));

          // First nav item (home) sits on the right.
          final home = tester.getCenter(find.text('الرئيسية'));
          final account = tester.getCenter(find.text('حسابي').last);
          expect(home.dx, greaterThan(account.dx));
          expect(find.byType(BunoPrimaryButton), findsOneWidget);
          await _leaveRental(tester);
        },
      );
    }
  }

  testWidgets('no map on home; "وريني كل المحطات القريبة" opens /stations', (
    tester,
  ) async {
    useFakeBattery(level: 80);
    await _pumpAt(tester, const Size(390, 844));
    expect(find.byType(MockMap), findsNothing);
    expect(find.text('محطة التحرير', findRichText: true), findsOneWidget);
    await tester.tap(find.text('وريني كل المحطات القريبة'));
    await tester.pumpAndSettle();
    expect(find.byType(StationsScreen), findsOneWidget);
  });

  testWidgets('20% or more: calm ring, nearest station, scan', (tester) async {
    useFakeBattery(level: 80);
    await _pumpAt(tester, const Size(390, 844));
    expect(find.bySemanticsLabel(RegExp('بطارية موبايلك 80%')), findsOneWidget);
    expect(
      find.text('أقرب محطة على بعد [الوقت]', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('امسح وخد بونو'), findsOneWidget);
    expect(_ringColor(tester), BunoColors.success);
  });

  testWidgets('below 20%: red ring, headline, reserve button opens /reserve', (
    tester,
  ) async {
    useFakeBattery(level: 12);
    await _pumpAt(tester, const Size(390, 844));
    expect(_ringColor(tester), BunoColors.error);
    expect(find.text('موبايلك هيفصل قريب', findRichText: true), findsOneWidget);
    await tester.tap(find.text('احجزلي وودّيني'));
    await tester.pumpAndSettle();
    expect(find.byType(ReserveScreen), findsOneWidget);
  });

  testWidgets('charging from Buno: green ring, gain since pickup, return', (
    tester,
  ) async {
    await _enter(tester, HomeMode.buno);
    await _pumpAt(tester, const Size(390, 844));
    expect(_ringColor(tester), BunoColors.primary);
    expect(find.text('بيشحن من بونو', findRichText: true), findsOneWidget);
    expect(find.textContaining('+16%', findRichText: true), findsOneWidget);
    expect(find.text('موبايلك هيفصل قريب', findRichText: true), findsNothing);
    await tester.tap(find.text('رجّعه'));
    await tester.pumpAndSettle();
    expect(find.byType(ReturnScreen), findsOneWidget);
    await _leaveRental(tester);
  });

  testWidgets('interactions: CTA, bottom nav', (tester) async {
    // Charged phone: the main button scans (below 20% it reserves).
    useFakeBattery(level: 80);
    await _pumpAt(tester, const Size(390, 844));

    // The scan CTA opens /scan.
    await tester.tap(find.byType(BunoPrimaryButton));
    await tester.pumpAndSettle();
    expect(find.byType(ScanScreen), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('قفل'));
    await tester.pumpAndSettle();

    BunoBottomNav nav() => tester.widget(find.byType(BunoBottomNav));
    expect(nav().currentIndex, 0);
    // The nav now switches screens: Wallet opens with its tab selected.
    await tester.tap(find.text('المحفظة'));
    await tester.pumpAndSettle();
    expect(find.byType(WalletScreen), findsOneWidget);
    expect(nav().currentIndex, 2);
    expect(tester.takeException(), isNull);
  });
}
