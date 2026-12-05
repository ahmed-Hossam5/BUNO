import 'package:buno/data/mock_rental.dart';
import 'package:buno/data/mock_station_info.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/rental/verifying_screen.dart';
import 'package:buno/screens/rental/unlocking_screen.dart';
import 'package:buno/screens/rental/release_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fake_battery.dart';
import 'reduced_motion.dart';

void main() {
  setUp(useFakeBattery);
  setUp(useReducedMotion);
  setUp(() {
    rentalSession.reset();
    rentalSession.setBalance(50);
    stationClock = () => DateTime(2026, 11, 9, 12);
  });
  tearDown(() {
    rentalSession.debugUnlockOutcome = MockUnlockOutcome.success;
    rentalSession.unlockTimeout = const Duration(seconds: 10);
    rentalSession.reset();
    stationClock = DateTime.now;
  });

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(const BunoApp());
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pump();
  }

  for (final scenario in [
    'unknown',
    'closed',
    'empty',
    'low charge',
    'balance',
    'failure',
  ]) {
    testWidgets('verification recovers from $scenario without opening a bay', (
      tester,
    ) async {
      var station = mockStations.first;
      var bay = 0;
      switch (scenario) {
        case 'unknown':
          station = Station(
            id: 'unknown',
            code: 'BUN-99',
            name: 'Unknown',
            walkMinutes: 1,
            bays: [90],
          );
        case 'closed':
          station = mockStations[4];
        case 'empty':
          bay = 3;
        case 'low charge':
          bay = 2;
        case 'balance':
          rentalSession.setBalance(0);
        case 'failure':
          rentalSession.debugUnlockOutcome = MockUnlockOutcome.failure;
      }
      final balance = rentalSession.balance;
      await open(tester, VerifyingScreen(station: station, bayIndex: bay));
      for (var i = 0; i < 4; i++) {
        await tester.pump(VerifyingScreen.checkDuration);
      }
      await tester.pump(rentalSession.unlockDelay);
      await tester.pumpAndSettle();
      expect(find.byType(VerifyingScreen), findsOneWidget);
      expect(find.byType(UnlockingScreen), findsNothing);
      expect(rentalSession.balance, balance);
      expect(rentalSession.state, RentalState.idle);
      await tester.tap(find.text('رجوع').last);
      await tester.pumpAndSettle();
      expect(find.byType(VerifyingScreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('unacknowledged unlock times out; retry really unlocks', (
    tester,
  ) async {
    rentalSession.debugUnlockOutcome = MockUnlockOutcome.timeout;
    rentalSession.unlockTimeout = const Duration(seconds: 2);
    await open(tester, const UnlockingScreen());
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('الخانة مفتحتش · مفيش فلوس اتخصمت'), findsOneWidget);
    expect(rentalSession.state, RentalState.idle);
    expect(rentalSession.balance, 50);
    rentalSession.debugUnlockOutcome = MockUnlockOutcome.success;
    await tester.tap(find.text('جرّب تاني'));
    await tester.pump();
    expect(rentalSession.state, RentalState.unlocking);
    await tester.pump(rentalSession.unlockDelay);
    for (var i = 0; i < 5; i++) {
      await tester.pump(UnlockingScreen.stageDuration);
    }
    await tester.pumpAndSettle();
    expect(find.byType(ReleaseScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('timeout allows back and dispose cancels screen timers', (
    tester,
  ) async {
    rentalSession.debugUnlockOutcome = MockUnlockOutcome.timeout;
    rentalSession.unlockTimeout = const Duration(seconds: 1);
    await open(tester, const UnlockingScreen());
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رجوع').last);
    await tester.pumpAndSettle();
    expect(find.byType(UnlockingScreen), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
    expect(tester.takeException(), isNull);
    expect(rentalSession.state, RentalState.idle);
  });
}
