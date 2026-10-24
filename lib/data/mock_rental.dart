import 'package:flutter/foundation.dart';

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

  /// Bays that hold a power bank.
  int get readyCount => bays.where((b) => b != null).length;

  /// Bays a power bank can be returned to.
  int get emptyCount => bays.length - readyCount;

  /// Bay holding the most-charged unit (first one on a tie); null if empty.
  int? get bestBayIndex {
    int? best;
    for (var i = 0; i < bays.length; i++) {
      final c = bays[i];
      if (c != null && (best == null || c > bays[best]!)) best = i;
    }
    return best;
  }
}

/// Stand-in station list until the real backend exists.
final mockStations = [
  Station(id: 'st-01', code: 'BUN-01', name: 'محطة التحرير', walkMinutes: 4, bays: [92, 88, 15, 71, null, 64, 9, null]),
  Station(id: 'st-02', code: 'BUN-02', name: 'محطة الزمالك', walkMinutes: 9, bays: [64, null, null, 91, 33, null, 100, 48]),
  Station(id: 'st-03', code: 'BUN-03', name: 'محطة مدينة نصر', walkMinutes: 15, bays: [null, null, null, null, null, null, null, null]),
  Station(id: 'st-04', code: 'BUN-04', name: 'محطة المعادي', walkMinutes: 22, bays: [100, 100, 83, 57, 45, 20, 12, null]),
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

/// Lowest balance (EGP) that covers the first hour. Placeholder until real
/// pricing exists; /confirm shows the low-balance sheet below it.
const mockMinBalance = 20.0;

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
  }) : _clock = clock ?? DateTime.now;

  /// Simulated time for the bay to release the power bank.
  final Duration unlockDelay;
  final DateTime Function() _clock;

  /// Wallet balance in EGP.
  double balance;

  RentalState _state = RentalState.idle;
  Station? _station;
  int? _bayIndex;
  int? _unitCharge;
  DateTime? _startedAt;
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
  /// bay that holds a power bank. Nothing is charged yet.
  Future<void> unlock(Station station, int bayIndex) async {
    if (_state != RentalState.idle && _state != RentalState.returned) {
      throw StateError('Already renting (state: $_state)');
    }
    final charge = station.bays[bayIndex];
    if (charge == null) {
      throw ArgumentError.value(bayIndex, 'bayIndex', 'Bay is empty');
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
    _returnStation = null;
    _returnBayIndex = null;
  }

  void _setState(RentalState next) {
    _state = next;
    notifyListeners();
  }
}

/// The one session the screens read.
final rentalSession = RentalSession(balance: 50);
