import 'package:buno/data/mock_rental.dart';
import 'package:buno/data/mock_station_info.dart';
import 'package:buno/data/phone_battery.dart';
import 'package:buno/screens/home/home_map.dart';
import 'package:buno/screens/home/home_screen.dart';
import 'package:buno/screens/home/home_card.dart';
import 'package:buno/app_routes.dart';
import 'package:buno/data/home_debug.dart';
import 'package:buno/screens/history/history_screen.dart';
import 'package:buno/screens/home/home_top_bar.dart';
import 'package:buno/screens/home/station_parts.dart';
import 'package:buno/screens/map/map_tab.dart';
import 'package:buno/screens/shell/main_shell.dart';
import 'package:buno/screens/rental/return_screen.dart';
import 'package:buno/screens/reserve/reserve_screen.dart';
import 'package:buno/theme/buno_tokens.dart';
import 'package:buno/screens/stations/stations_screen.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/scan/scan_screen.dart';
import 'package:buno/screens/wallet/wallet_screen.dart';
import 'package:buno/widgets/buno_back_button.dart';
import 'package:buno/widgets/buno_bottom_nav.dart';
import 'package:buno/widgets/buno_buttons.dart';
import 'package:buno/widgets/buno_logo.dart';
import 'package:buno/widgets/buno_pressable.dart';
import 'package:buno/widgets/buno_text_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart' show FlutterMap;
import 'package:latlong2/latlong.dart' show LatLng;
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

Future<void> _pumpAt(
  WidgetTester tester,
  Size size, {
  String route = AppRoutes.home,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(BunoApp(key: UniqueKey(), initialRoute: route));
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

Future<void> _tapNav(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(BunoBottomNav), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

MainTab _tab(WidgetTester tester) =>
    tester.state<MainShellState>(find.byType(MainShell)).tab;

void main() {
  setUpAll(loadBunoFonts);
  setUp(() => stationClock = () => DateTime(2026, 11, 9, 12));
  tearDown(() => stationClock = DateTime.now);
  setUp(useFakeBattery);
  setUp(useReducedMotion);
  setUp(useFakeScanCamera);
  tearDown(HomeDebug.reset);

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
      final at = '${size.width.toInt()}x${size.height.toInt()}';
      testWidgets('الرئيسية ${mode.name}: no overflow and RTL at $at', (
        tester,
      ) async {
        await _enter(tester, mode);
        await _pumpAt(tester, size);
        expect(tester.takeException(), isNull);
        if (mode == HomeMode.low) {
          final reserve = tester.getSize(find.byWidgetPredicate(
            (w) => w is BunoPressable && w.semanticLabel == 'احجزلي بونو',
          ));
          final ask = tester.getSize(find.ancestor(
            of: find.text('اطلب من صاحبك').first,
            matching: find.byType(BunoTextLink),
          ).first);
          expect(reserve.height, greaterThanOrEqualTo(48));
          expect(ask.height, greaterThanOrEqualTo(48));
        }
        expect(
          Directionality.of(tester.element(find.byType(HomeScreen))),
          TextDirection.rtl,
        );

        // RTL: logo on the right, bell on the left.
        expect(
          tester.getCenter(find.byType(BunoLogo)).dx,
          greaterThan(size.width / 2),
        );
        expect(
          tester.getCenter(find.byType(HomeBellButton)).dx,
          lessThan(size.width / 2),
        );

        // Nav: الرئيسية on the right, حسابي on the left, scan in the middle.
        final home = tester.getCenter(find.text('الرئيسية'));
        final account = tester.getCenter(find.text('حسابي'));
        expect(home.dx, greaterThan(account.dx));
        expect(
          tester.getCenter(find.bySemanticsLabel('امسح')).dx,
          closeTo(size.width / 2, 1),
        );
        // Only the rental card has a primary button.
        expect(
          find.byType(BunoPrimaryButton),
          mode == HomeMode.buno ? findsOneWidget : findsNothing,
        );
        await _leaveRental(tester);
      });

      testWidgets('الخريطة ${mode.name}: no overflow and RTL at $at', (
        tester,
      ) async {
        await _enter(tester, mode);
        await _pumpAt(tester, size, route: AppRoutes.map);
        expect(tester.takeException(), isNull);
        expect(
          Directionality.of(tester.element(find.byType(MapTab))),
          TextDirection.rtl,
        );
        expect(find.bySemanticsLabel('دوّر على محطة أو مكان'), findsOneWidget);
        // Search on the right, list button on the left.
        expect(
          tester.getCenter(find.bySemanticsLabel('دوّر على محطة أو مكان')).dx,
          greaterThan(tester.getCenter(find.bySemanticsLabel('كل المحطات')).dx),
        );
        // The selected card sits in the screen, 12 from the start (right).
        final card = tester.getRect(
          find.byWidgetPredicate((w) => w is MapStationCard && w.selected),
        );
        expect(card.right, closeTo(size.width - 12, 0.5));
        expect(card.width, lessThanOrEqualTo(MapTab.cardWidth + 0.5));
        expect(
          find.byType(BunoPrimaryButton),
          findsNothing,
          reason: 'scan lives in the nav',
        );
        await _leaveRental(tester);
      });
    }
  }

  group('الرئيسية', () {
    testWidgets('battery card: ring, and a line for each level', (
      tester,
    ) async {
      for (final (level, title) in [
        (80, 'موبايلك شحنه كويس'),
        (30, 'قرب يخلص'),
        (12, 'اشحن دلوقتي'),
      ]) {
        useFakeBattery(level: level);
        await _pumpAt(tester, const Size(390, 844));
        expect(
          find.text(title, findRichText: true),
          findsOneWidget,
          reason: '$level%',
        );
        expect(find.text('$level%'), findsOneWidget);
        expect(
          find.textContaining('هنبلغك بأقرب محطة', findRichText: true),
          findsOneWidget,
        );
      }
    });

    testWidgets(
      'nearest station: preview opens الخريطة with it selected; directions',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844));
        expect(find.text('محطة التحرير', findRichText: true), findsOneWidget);
        expect(find.byType(BayStrip), findsOneWidget);
        expect(find.byType(WalkChip), findsOneWidget);

        await tester.tap(find.bySemanticsLabel(RegExp('^الاتجاهات لـالتحرير')));
        await tester.pumpAndSettle();
        expect(find.byType(StationsScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(StationsScreen))).pop();
        await tester.pumpAndSettle();

        await tester.tap(
          find.bySemanticsLabel('افتح محطة التحرير على الخريطة'),
        );
        await tester.pumpAndSettle();
        expect(_tab(tester), MainTab.map);
        expect(
          tester.widget<HomeMap>(find.byType(HomeMap)).selected!.code,
          'BUN-01',
        );
      },
    );

    testWidgets('a favourite chip opens الخريطة with it selected', (
      tester,
    ) async {
      useFakeBattery(level: 80);
      await _pumpAt(tester, const Size(390, 844));
      expect(find.text('محطاتك المفضلة', findRichText: true), findsOneWidget);
      final zamalek = mockStations[1];
      await tester.ensureVisible(find.bySemanticsLabel(RegExp('^الزمالك، ')));
      await tester.tap(find.bySemanticsLabel(RegExp('^الزمالك، ')));
      await tester.pumpAndSettle();
      expect(_tab(tester), MainTab.map);
      expect(
        tester.widget<HomeMap>(find.byType(HomeMap)).selected!.code,
        zamalek.code,
      );
    });

    testWidgets('last trip: "رحلاتي" opens the trips, back comes home', (
      tester,
    ) async {
      useFakeBattery(level: 80);
      await _pumpAt(tester, const Size(390, 844));
      await tester.scrollUntilVisible(
        find.text('آخر رحلة', findRichText: true),
        100,
        scrollable: find
            .descendant(
              of: find.byType(HomeScreen),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('رحلاتي'));
      await tester.pumpAndSettle();
      expect(find.byType(HistoryScreen), findsOneWidget);
      await tester.tap(find.byType(BunoBackButton));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('below 20%: "احجزلي بونو" reserves', (tester) async {
      useFakeBattery(level: 12);
      await _pumpAt(tester, const Size(390, 844));
      await tester.tap(find.text('احجزلي بونو'));
      await tester.pumpAndSettle();
      expect(find.byType(ReserveScreen), findsOneWidget);
    });

    testWidgets('renting: the blue rental card replaces the nearest station', (
      tester,
    ) async {
      await _enter(tester, HomeMode.buno);
      await _pumpAt(tester, const Size(390, 844));
      expect(find.text('معاك بونو'), findsOneWidget);
      expect(find.text('[السعر]'), findsOneWidget);
      expect(
        find.textContaining('أقرب مكان للإرجاع', findRichText: true),
        findsOneWidget,
      );
      expect(find.byType(BayStrip), findsNothing);
      final button = tester.widget<BunoPrimaryButton>(
        find.byType(BunoPrimaryButton),
      );
      expect(button.label, 'امسح ورجّع');
      expect(button.color, HomeCalm.returnBlue);
      // The timer counts up every second.
      final before = HomeReturnBody.clock(rentalSession.elapsed);
      expect(find.text(before), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text(HomeReturnBody.clock(rentalSession.elapsed)),
        findsOneWidget,
      );
      await tester.tap(find.text('امسح ورجّع'));
      await tester.pumpAndSettle();
      expect(find.byType(ReturnScreen), findsOneWidget);
      await _leaveRental(tester);
    });

    testWidgets('debug: long-press the logo flips between taking and renting', (
      tester,
    ) async {
      useFakeBattery(level: 80);
      await _pumpAt(tester, const Size(390, 844));
      await tester.longPress(find.byType(BunoLogo));
      await tester.pump();
      expect(find.text('معاك بونو'), findsOneWidget);
      await tester.longPress(find.byType(BunoLogo));
      await tester.pump();
      expect(find.text('معاك بونو'), findsNothing);
      expect(find.byType(BayStrip), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('nav', () {
    testWidgets(
      'scan opens the scanner from any tab; while renting the return scan',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844));
        await tester.tap(find.bySemanticsLabel('امسح'));
        await tester.pumpAndSettle();
        expect(find.byType(ScanScreen), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('قفل'));
        await tester.pumpAndSettle();

        await _tapNav(tester, 'المحفظة');
        expect(find.byType(WalletScreen), findsOneWidget);
        expect(
          tester.widget<BunoBottomNav>(find.byType(BunoBottomNav)).currentIndex,
          2,
        );
        await tester.tap(find.bySemanticsLabel('امسح'));
        await tester.pumpAndSettle();
        expect(find.byType(ScanScreen), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('قفل'));
        await tester.pumpAndSettle();

        HomeDebug.setRenting(true);
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('امسح'));
        await tester.pumpAndSettle();
        expect(find.byType(ReturnScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'tabs keep their state: a station picked on الخريطة stays picked',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844));
        expect(
          find.text('رحلاتي', findRichText: true),
          findsWidgets,
          reason: 'on home, not in the nav',
        );
        expect(
          find.descendant(
            of: find.byType(BunoBottomNav),
            matching: find.text('رحلاتي'),
          ),
          findsNothing,
        );
        await _tapNav(tester, 'الخريطة');
        expect(find.byType(MapTab), findsOneWidget);
        final other = tester
            .widget<HomeStationMarker>(find.byType(HomeStationMarker).first)
            .station;
        tester
            .widget<HomeStationMarker>(find.byType(HomeStationMarker).first)
            .onTap!();
        await tester.pumpAndSettle();
        await _tapNav(tester, 'حسابي');
        await _tapNav(tester, 'الخريطة');
        expect(
          tester.widget<HomeMap>(find.byType(HomeMap)).selected!.id,
          other.id,
        );
      },
    );
  });

  group('الخريطة', () {
    testWidgets(
      'calm map, user dot, route and walk chip to the nearest, cards',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
        // Tests have no network: the drawn calm map stands in for the tiles.
        expect(find.byType(CalmMap), findsOneWidget);
        expect(find.byType(FlutterMap), findsNothing);
        final tahrir = mockStations.first;
        expect(
          find.bySemanticsLabel('التحرير، ${tahrir.readyCount} جاهزين'),
          findsWidgets,
        );
        expect(
          tester
              .widget<HomeSelectedPin>(find.byType(HomeSelectedPin))
              .station
              .id,
          tahrir.id,
        );
        expect(find.byType(WalkChip), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is RoutePainter,
          ),
          findsOneWidget,
        );
        final selectedCard = tester.widget<MapStationCard>(
          find.byWidgetPredicate((w) => w is MapStationCard && w.selected),
        );
        expect(selectedCard.station.id, tahrir.id);
        // The user sits above the cards.
        expect(
          tester.getRect(find.byType(HomeUserDot)).bottom,
          lessThan(tester.getRect(find.byType(PageView)).top),
        );
        // Default filter: has a power bank.
        bool selectedChip(String label) => find
            .ancestor(
              of: find.text(label),
              matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.selected == true,
              ),
            )
            .evaluate()
            .isNotEmpty;
        expect(selectedChip('فيها باور بانك'), isTrue);
        expect(selectedChip('مكان للإرجاع'), isFalse);
      },
    );

    testWidgets('tapping a marker selects it and scrolls to its card', (
      tester,
    ) async {
      useFakeBattery(level: 80);
      await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
      final marker = tester.widget<HomeStationMarker>(
        find
            .byWidgetPredicate(
              (w) =>
                  w is HomeStationMarker &&
                  w.station.readyCount > 0 &&
                  w.count > 0,
            )
            .first,
      );
      marker.onTap!();
      await tester.pumpAndSettle();
      expect(
        tester.widget<HomeSelectedPin>(find.byType(HomeSelectedPin)).station.id,
        marker.station.id,
      );
      final selected = tester.widget<MapStationCard>(
        find.byWidgetPredicate((w) => w is MapStationCard && w.selected),
      );
      expect(selected.station.id, marker.station.id);
      expect(
        tester.getRect(find.byWidget(selected)).right,
        closeTo(390 - 12, 1),
      );
    });

    testWidgets(
      'swiping the cards selects the next station and moves the camera',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
        // RTL: the next card is on the left; swipe it in from left to right.
        await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
        await tester.pumpAndSettle();
        final map = tester.widget<HomeMap>(find.byType(HomeMap));
        expect(map.selected!.id, isNot(mockStations.first.id));
        expect(map.focus, isA<LatLng>());
      },
    );

    testWidgets('filters: return space shows stations with free slots', (
      tester,
    ) async {
      useFakeBattery(level: 80);
      await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
      await tester.tap(find.text('مكان للإرجاع'));
      await tester.pumpAndSettle();
      final shown = tester.widget<HomeMap>(find.byType(HomeMap)).stations;
      expect(shown.every((s) => s.emptyCount > 0), isTrue);
      expect(shown, isNotEmpty);
    });

    testWidgets(
      'a card: directions opens the stations map; tap opens the station',
      (tester) async {
        useFakeBattery(level: 80);
        await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
        await tester.tap(find.bySemanticsLabel('الاتجاهات لـالتحرير'));
        await tester.pumpAndSettle();
        expect(find.byType(StationsScreen), findsOneWidget);
      },
    );

    testWidgets('renting: blue markers count free slots', (tester) async {
      await _enter(tester, HomeMode.buno);
      await _pumpAt(tester, const Size(390, 844), route: AppRoutes.map);
      final pin = tester.widget<HomeSelectedPin>(find.byType(HomeSelectedPin));
      expect(pin.accent, HomeCalm.returnBlue);
      expect(pin.count, pin.station.emptyCount);
      await _leaveRental(tester);
    });
  });

  test('battery colour: green from 50, amber from 20, red below', () {
    expect(HomeBatteryPill.colorFor(80), BunoColors.primary);
    expect(HomeBatteryPill.colorFor(50), BunoColors.primary);
    expect(HomeBatteryPill.colorFor(49), BunoColors.warning);
    expect(HomeBatteryPill.colorFor(20), BunoColors.warning);
    expect(HomeBatteryPill.colorFor(19), BunoColors.error);
  });
}
