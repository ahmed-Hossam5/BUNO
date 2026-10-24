import 'package:flutter/foundation.dart';

/// Lowest charge (percent) a unit needs to be rented out.
const minReadyCharge = 20;

/// A Buno station. Each bay holds a power bank's charge in percent, or null
/// when the bay is empty. Bays change as units are picked up and returned.
class Station {
  Station({
    required this.id,
    required this.code,
    required this.name,
    required this.walkMinutes,
    required List<int?> bays,
  }) : bays = List.of(bays, growable: false);

  final String id;

  /// Printed on the station and in its QR, e.g. `BUN-01`.
  final String code;
  final String name;
  final int walkMinutes;
  final List<int?> bays;

  /// Whether bay [i] holds a unit charged enough to rent ([minReadyCharge]).
  bool isReady(int i) => (bays[i] ?? -1) >= minReadyCharge;

  /// Bays holding a unit ready to rent.
  int get readyCount => Iterable<int>.generate(bays.length).where(isReady).length;

  /// Bays a power bank can be returned to.
  int get emptyCount => bays.where((b) => b == null).length;

  /// First empty bay; null when the station is full.
  int? get firstEmptyBay {
    final i = bays.indexOf(null);
    return i < 0 ? null : i;
  }

  /// Charge of the best ready unit ([bestBayIndex]); null if none is ready.
  int? get bestCharge {
    final i = bestBayIndex;
    return i == null ? null : bays[i];
  }

  /// Charge shown for the station on /stations: the best ready unit, else
  /// the best low one (below [minReadyCharge]); null when every bay is empty.
  int? get topCharge {
    int? top;
    for (final c in bays) {
      if (c != null && (top == null || c > top)) top = c;
    }
    return top;
  }

  /// Ready bay holding the most-charged unit (first one on a tie); null if
  /// none is ready.
  int? get bestBayIndex {
    int? best;
    for (var i = 0; i < bays.length; i++) {
      if (isReady(i) && (best == null || bays[i]! > bays[best]!)) best = i;
    }
    return best;
  }
}

/// Stand-in station list until the real backend exists. One of each case on
/// /stations: best ready 92% (green), 41% (amber), only low units (red),
/// empty (grey).
final mockStations = [
  Station(id: 'st-01', code: 'BUN-01', name: 'محطة التحرير', walkMinutes: 4, bays: [92, 88, 15, 71, null, 64, 9, null]),
  Station(id: 'st-02', code: 'BUN-02', name: 'محطة الزمالك', walkMinutes: 9, bays: [15, null, null, 9, null, null, null, null]),
  Station(id: 'st-03', code: 'BUN-03', name: 'محطة مدينة نصر', walkMinutes: 15, bays: [null, null, null, null, null, null, null, null]),
  Station(id: 'st-04', code: 'BUN-04', name: 'محطة المعادي', walkMinutes: 22, bays: [41, 33, 27, null, 25, 22, 12, null]),
];

/// The station whose code appears in [raw] (a typed `BUN-01`, or QR text that
/// contains it; case and the dash are optional). Null when none matches.
Station? stationByCode(String? raw) {
  final m = RegExp(r'BUN-?(\d{2})', caseSensitive: false).firstMatch(raw ?? '');
  if (m == null) return null;
  final code = 'BUN-${m[1]}';
  for (final s in mockStations) {
    if (s.code == code) return s;
  }
  return null;
}

/// Closest station (by walk) with an empty bay to return to; null when
/// every station is full.
Station? nearestReturnStation() {
  Station? best;
  for (final s in mockStations) {
    if (s.emptyCount > 0 && (best == null || s.walkMinutes < best.walkMinutes)) best = s;
  }
  return best;
}

/// Lowest balance (EGP) that covers the first hour. Placeholder until real
/// pricing exists; /confirm shows the low-balance sheet below it.
const mockMinBalance = 20.0;

/// A rental that ended: picked up at [station], returned to [returnStation].
class FinishedTrip {
  const FinishedTrip({
    required this.station,
    required this.returnStation,
    required this.startedAt,
    required this.endedAt,
  });

  final Station station;
  final Station returnStation;
  final DateTime startedAt;
  final DateTime endedAt;

  Duration get duration => endedAt.difference(startedAt);
}

/// Three past trips so /history has something to show.
List<FinishedTrip> _seedTrips() {
  final now = DateTime.now();
  FinishedTrip trip(int daysAgo, int from, int to, Duration length) {
    final end = DateTime(now.year, now.month, now.day - daysAgo, 18, 30);
    return FinishedTrip(
      station: mockStations[from],
      returnStation: mockStations[to],
      startedAt: end.subtract(length),
      endedAt: end,
    );
  }

  return [
    trip(1, 0, 1, const Duration(hours: 1, minutes: 12)),
    trip(3, 1, 1, const Duration(minutes: 48)),
    trip(5, 3, 0, const Duration(hours: 2)),
  ];
}

/// idle → unlocking → released (bay open, unit not taken yet) → active
/// (unit taken, time and cost running) → returned.
enum RentalState { idle, unlocking, released, active, returned }

/// The user's current rental. Screens listen to [rentalSession] and call
/// [unlock] / [confirmPickup] / [returnTo] / [finish] / [reset]; nothing is
/// sent anywhere.
class RentalSession extends ChangeNotifier {
  RentalSession({
    this.balance = 0,
    this.unlockDelay = const Duration(milliseconds: 700),
    DateTime Function()? clock,
    List<FinishedTrip> history = const [],
  })  : _clock = clock ?? DateTime.now,
        _history = List.of(history);

  /// Simulated time for the bay to release the power bank.
  final Duration unlockDelay;
  final DateTime Function() _clock;

  /// Wallet balance in EGP.
  double balance;

  final List<FinishedTrip> _history;

  /// Finished trips, newest first; [finish] adds one.
  List<FinishedTrip> get history => List.unmodifiable(_history);

  RentalState _state = RentalState.idle;
  Station? _station;
  int? _bayIndex;
  int? _unitCharge;
  DateTime? _startedAt;
  DateTime? _endedAt;
  Station? _returnStation;
  int? _returnBayIndex;

  RentalState get state => _state;

  /// Where the unit was picked up.
  Station? get station => _station;
  int? get bayIndex => _bayIndex;

  /// Charge (percent) of the rented unit, read from its bay at unlock.
  int? get unitCharge => _unitCharge;

  /// Set when the unit is taken ([confirmPickup]); null before that.
  DateTime? get startedAt => _startedAt;

  /// Where the unit was returned ([returnTo]); null until then.
  Station? get returnStation => _returnStation;
  int? get returnBayIndex => _returnBayIndex;

  /// Unlocks [bayIndex] at [station]: unlocking, then released once
  /// [unlockDelay] has passed. Only from idle or returned, and only for a
  /// bay that holds a ready unit ([Station.isReady]). Nothing is charged yet.
  Future<void> unlock(Station station, int bayIndex) async {
    if (_state != RentalState.idle && _state != RentalState.returned) {
      throw StateError('Already renting (state: $_state)');
    }
    final charge = station.bays[bayIndex];
    if (charge == null) {
      throw ArgumentError.value(bayIndex, 'bayIndex', 'Bay is empty');
    }
    if (!station.isReady(bayIndex)) {
      throw ArgumentError.value(bayIndex, 'bayIndex', 'Unit is below $minReadyCharge%');
    }
    _clear();
    _station = station;
    _bayIndex = bayIndex;
    _unitCharge = charge;
    _setState(RentalState.unlocking);

    await Future<void>.delayed(unlockDelay);
    // Cancelled (reset) while the bay was unlocking.
    if (_state != RentalState.unlocking || _station != station) return;
    _setState(RentalState.released);
  }

  /// The user took the unit out of the open bay: the bay empties and the
  /// rental starts (released → active).
  void confirmPickup() {
    if (_state != RentalState.released) {
      throw StateError('No open bay to pick up from (state: $_state)');
    }
    _station!.bays[_bayIndex!] = null;
    _startedAt = _clock();
    _setState(RentalState.active);
  }

  /// Time since the power bank was taken; zero unless active.
  Duration get elapsed => _state == RentalState.active ? _clock().difference(_startedAt!) : Duration.zero;

  /// Length of the rental: running while active, fixed once returned
  /// ([finish]); null before pickup.
  Duration? get duration => switch (_state) {
        RentalState.active => elapsed,
        RentalState.returned => _endedAt!.difference(_startedAt!),
        _ => null,
      };

  /// The unit went into empty bay [bayIndex] at [station] (any station). The
  /// bay fills with the unit's charge; call [finish] afterwards.
  void returnTo(Station station, int bayIndex) {
    if (_state != RentalState.active) {
      throw StateError('Nothing to return (state: $_state)');
    }
    if (_returnStation != null) {
      throw StateError('Already returned to ${_returnStation!.id}');
    }
    if (station.bays[bayIndex] != null) {
      throw ArgumentError.value(bayIndex, 'bayIndex', 'Bay is not empty');
    }
    station.bays[bayIndex] = _unitCharge;
    _returnStation = station;
    _returnBayIndex = bayIndex;
    notifyListeners();
  }

  /// Ends the rental after [returnTo] and takes [cost] (EGP) from [balance].
  void finish({double cost = 0}) {
    if (_state != RentalState.active || _returnStation == null) {
      throw StateError('Return the unit to a bay first (state: $_state)');
    }
    balance -= cost;
    _endedAt = _clock();
    _history.insert(
      0,
      FinishedTrip(
        station: _station!,
        returnStation: _returnStation!,
        startedAt: _startedAt!,
        endedAt: _endedAt!,
      ),
    );
    _setState(RentalState.returned);
  }

  /// Back to idle: after the receipt is dismissed, or to cancel while the
  /// bay is open (released) before anything is charged. Not while active,
  /// since the unit is out of its bay.
  void reset() {
    if (_state == RentalState.active) {
      throw StateError('The unit is out; return it first');
    }
    _clear();
    _setState(RentalState.idle);
  }

  void _clear() {
    _station = null;
    _bayIndex = null;
    _unitCharge = null;
    _startedAt = null;
    _endedAt = null;
    _returnStation = null;
    _returnBayIndex = null;
  }

  void _setState(RentalState next) {
    _state = next;
    notifyListeners();
  }
}

/// The one session the screens read.
final rentalSession = RentalSession(balance: 50, history: _seedTrips());
