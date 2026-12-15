import 'package:buno/data/mock_rental.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fresh stations per test: bays change as units are taken and returned.
Station _pickup() => Station(
  id: 'a',
  code: 'BUN-91',
  name: 'A',
  walkMinutes: 3,
  bays: [80, 95, null],
);
Station _dropoff() => Station(
  id: 'b',
  code: 'BUN-92',
  name: 'B',
  walkMinutes: 8,
  bays: [70, null],
);

void main() {
  test(
    'session rejects closed stations, insufficient balance and invalid bays',
    () async {
      final session = RentalSession(balance: 50, unlockDelay: Duration.zero);
      addTearDown(session.dispose);
      await expectLater(
        session.unlock(mockStations[4], 0),
        throwsA(isA<StationClosedError>()),
      );
      session.setBalance(mockMinBalance - 1);
      await expectLater(
        session.unlock(mockStations.first, 0),
        throwsA(isA<InsufficientBalanceError>()),
      );
      session.setBalance(50);
      await expectLater(
        session.unlock(mockStations.first, -1),
        throwsA(isA<InvalidBayError>()),
      );
      await expectLater(
        session.unlock(mockStations.first, 4),
        throwsA(isA<InvalidBayError>()),
      );
      expect(session.state, RentalState.idle);
      expect(session.balance, 50);
    },
  );

  test('mock stations: six, with empty bays as null', () {
    expect(mockStations, hasLength(6));
    // The four-bay prototype includes one low unit and one empty bay.
    expect(mockStations[0].readyCount, 2);
    expect(mockStations[0].emptyCount, 1);
    expect(mockStations[1].readyCount, 0, reason: 'only 15% and 9% units');
    expect(mockStations[3].readyCount, 5);
    expect(mockStations[2].readyCount, 0);
    expect(mockStations.first.bays, hasLength(4));
    expect(mockStations.first.units, hasLength(4));
    expect(mockStations[1].bays, hasLength(8));
  });

  test('stations by code, best bay', () {
    expect(mockStations.map((s) => s.code), [
      'BUN-01',
      'BUN-02',
      'BUN-03',
      'BUN-04',
      'BUN-05',
      'BUN-06',
    ]);
    expect(stationByCode('BUN-02'), same(mockStations[1]));
    expect(stationByCode('bun04'), same(mockStations[3]));
    expect(stationByCode('https://buno.app/s/BUN-01'), same(mockStations[0]));
    expect(stationByCode('BUN-07'), isNull);
    expect(stationByCode(null), isNull);
    expect(mockStations[0].bestBayIndex, 0);
    expect(mockStations[3].bestBayIndex, 0);
    expect(mockStations[2].bestBayIndex, isNull);
  });

  test('top charge: best ready, else best low, null when empty', () {
    expect(mockStations.map((s) => s.topCharge), [92, 15, null, 41, 81, 90]);
    expect(mockStations[1].bestCharge, isNull);
  });

  test('units below minReadyCharge are not ready, never the best bay', () {
    final s = Station(
      id: 'c',
      code: 'BUN-93',
      name: 'C',
      walkMinutes: 1,
      bays: [19, 20, null],
    );
    expect([s.isReady(0), s.isReady(1), s.isReady(2)], [false, true, false]);
    expect(s.readyCount, 1);
    expect(s.emptyCount, 1);
    expect(s.bestBayIndex, 1);
    final low = Station(
      id: 'd',
      code: 'BUN-94',
      name: 'D',
      walkMinutes: 1,
      bays: [5, 19, null],
    );
    expect(low.readyCount, 0);
    expect(low.bestBayIndex, isNull);
  });

  test('idle -> unlocking -> released -> active -> returned -> idle', () async {
    var now = DateTime(2026, 10, 24, 12);
    final session = RentalSession(
      balance: 50,
      unlockDelay: Duration.zero,
      clock: () => now,
    );
    final states = <RentalState>[];
    session.addListener(() => states.add(session.state));
    final pickup = _pickup();
    final dropoff = _dropoff();

    final unlocking = session.unlock(pickup, 1);
    expect(session.state, RentalState.unlocking);
    expect(session.unitCharge, 95);

    await unlocking;
    // Bay open, unit not taken: no clock, bay still full.
    expect(session.state, RentalState.released);
    expect(session.startedAt, isNull);
    expect(session.elapsed, Duration.zero);
    expect(pickup.bays, [80, 95, null]);

    now = now.add(const Duration(minutes: 1));
    session.confirmPickup();
    expect(session.state, RentalState.active);
    expect(session.startedAt, DateTime(2026, 10, 24, 12, 1));
    expect(pickup.bays, [80, null, null]);

    now = now.add(const Duration(minutes: 12));
    expect(session.elapsed, const Duration(minutes: 12));
    expect(session.duration, const Duration(minutes: 12));

    session.returnTo(dropoff, 1);
    expect(dropoff.bays, [70, 95]);
    expect(session.returnStation, dropoff);
    expect(session.returnBayIndex, 1);
    expect(session.state, RentalState.active);

    session.finish();
    expect(session.state, RentalState.returned);
    expect(session.balance, 50);
    expect(session.settledCost, mockHourlyRentalPrice);
    expect(session.billableHours, 1);
    // The duration stops at finish.
    now = now.add(const Duration(minutes: 5));
    expect(session.duration, const Duration(minutes: 12));

    session.reset();
    expect(session.state, RentalState.idle);
    expect(session.station, isNull);
    expect(session.duration, isNull);
    expect(states, [
      RentalState.unlocking,
      RentalState.released,
      RentalState.active,
      RentalState.active, // returnTo: bays changed
      RentalState.returned,
      RentalState.idle,
    ]);
  });

  test(
    'cancelling while released charges nothing and leaves the bay full',
    () async {
      final session = RentalSession(balance: 50, unlockDelay: Duration.zero);
      final pickup = _pickup();

      await session.unlock(pickup, 0);
      session.reset();

      expect(session.state, RentalState.idle);
      expect(session.balance, 50);
      expect(pickup.bays, [80, 95, null]);
    },
  );

  test(
    'cancelling while unlocking reports cancellation and stays idle',
    () async {
      final session = RentalSession(
        balance: 50,
        unlockDelay: const Duration(milliseconds: 10),
      );

      final unlocking = session.unlock(_pickup(), 0);
      final cancelled = expectLater(
        unlocking,
        throwsA(isA<UnlockCancelledError>()),
      );
      session.reset();
      await cancelled;

      expect(session.state, RentalState.idle);
    },
  );

  test('old completion cannot release a newer unlock operation', () async {
    final session = RentalSession(
      balance: 50,
      unlockDelay: const Duration(milliseconds: 100),
    );
    addTearDown(session.dispose);
    final station = _pickup();
    final first = session.unlock(station, 0);
    final firstCancelled = expectLater(first, throwsA(isA<UnlockCancelledError>()));
    final firstId = session.unlockOperationId;
    await Future<void>.delayed(const Duration(milliseconds: 40));
    session.reset();
    await firstCancelled;
    final second = session.unlock(station, 0);
    expect(session.unlockOperationId, greaterThan(firstId));
    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(session.state, RentalState.unlocking);
    await second;
    expect(session.state, RentalState.released);
  });

  test(
    'return waits for station confirmation and settles started hours',
    () async {
      var now = DateTime(2026, 11, 9, 12);
      final session = RentalSession(
        balance: 50,
        unlockDelay: Duration.zero,
        returnDelay: const Duration(milliseconds: 30),
        clock: () => now,
      );
      addTearDown(session.dispose);
      final pickup = _pickup();
      final dropoff = _dropoff();
      await session.unlock(pickup, 0);
      session.confirmPickup();
      now = now.add(const Duration(minutes: 61));
      final returning = session.requestReturn(dropoff, 1);
      expect(session.state, RentalState.returning);
      expect(dropoff.bays[1], isNull);
      expect(session.settledCost, isNull);
      await expectLater(
        session.requestReturn(dropoff, 1),
        throwsA(isA<NothingToReturnError>()),
      );
      await returning;
      expect(session.state, RentalState.returned);
      expect(dropoff.bays[1], 80);
      expect(session.billableHours, 2);
      expect(session.settledCost, 2 * mockHourlyRentalPrice);
      expect(session.balance, 50 - session.settledCost!);
    },
  );

  for (final outcome in [
    MockReturnOutcome.failure,
    MockReturnOutcome.timeout,
  ]) {
    test('return $outcome leaves unit out and allows retry', () async {
      final session = RentalSession(
        balance: 50,
        unlockDelay: Duration.zero,
        returnDelay: const Duration(milliseconds: 10),
        returnTimeout: const Duration(milliseconds: 15),
      );
      addTearDown(session.dispose);
      final pickup = _pickup();
      final dropoff = _dropoff();
      await session.unlock(pickup, 0);
      session.confirmPickup();
      session.debugReturnOutcome = outcome;
      await expectLater(
        session.requestReturn(dropoff, 1),
        throwsA(isA<ReturnNotConfirmedError>()),
      );
      expect(session.state, RentalState.active);
      expect(dropoff.bays[1], isNull);
      expect(session.settledCost, isNull);
      session.debugReturnOutcome = MockReturnOutcome.success;
      await session.requestReturn(dropoff, 1);
      expect(session.state, RentalState.returned);
    });
  }

  test('return rejects an occupied bay with a typed error', () async {
    final session = RentalSession(balance: 50, unlockDelay: Duration.zero);
    addTearDown(session.dispose);
    await session.unlock(_pickup(), 0);
    session.confirmPickup();
    await expectLater(
      session.requestReturn(_dropoff(), 0),
      throwsA(isA<BayNotEmptyError>()),
    );
    expect(session.state, RentalState.active);
  });

  test('rejects invalid transitions', () async {
    final session = RentalSession(balance: 50, unlockDelay: Duration.zero);
    final pickup = _pickup();
    final dropoff = _dropoff();

    expect(() => session.confirmPickup(), throwsStateError);
    expect(() => session.finish(), throwsStateError);
    await expectLater(session.unlock(pickup, 2), throwsA(isA<EmptyBayError>()));

    await session.unlock(pickup, 0);
    await expectLater(
      session.unlock(pickup, 1),
      throwsA(isA<RentalBusyError>()),
    );
    expect(() => session.returnTo(dropoff, 1), throwsStateError);
    expect(() => session.finish(), throwsStateError);

    session.confirmPickup();
    expect(() => session.reset(), throwsStateError);
    expect(
      () => session.finish(),
      throwsStateError,
      reason: 'not returned yet',
    );
    expect(
      () => session.returnTo(dropoff, 0),
      throwsArgumentError,
      reason: 'bay is full',
    );

    session.returnTo(dropoff, 1);
    expect(
      () => session.returnTo(pickup, 0),
      throwsStateError,
      reason: 'already returned',
    );
  });

  test('unlock rejects a unit below minReadyCharge', () async {
    final session = RentalSession(balance: 50, unlockDelay: Duration.zero);
    final station = Station(
      id: 'e',
      code: 'BUN-95',
      name: 'E',
      walkMinutes: 1,
      bays: [19, 20],
    );

    await expectLater(
      session.unlock(station, 0),
      throwsA(isA<LowChargeError>()),
    );
    expect(session.state, RentalState.idle);
    expect(session.station, isNull);

    await session.unlock(station, 1);
    expect(session.state, RentalState.released);
    expect(session.unitCharge, 20);
  });

  test('nearest return station has an empty bay', () {
    final s = nearestReturnStation()!;
    expect(s.emptyCount, greaterThan(0));
    for (final o in mockStations.where((o) => o.emptyCount > 0)) {
      expect(s.walkMinutes, lessThanOrEqualTo(o.walkMinutes));
    }
    expect(s.bays[s.firstEmptyBay!], isNull);
  });

  test('a single global session starts idle', () {
    expect(identical(rentalSession, rentalSession), isTrue);
    expect(rentalSession.state, RentalState.idle);
  });
}
