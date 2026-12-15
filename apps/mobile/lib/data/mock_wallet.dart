import 'package:flutter/foundation.dart';

import '../l10n/buno_locale.dart';
import 'mock_rental.dart';
import 'mock_topup.dart';
import 'notification_service.dart';

/// Where a top-up is: sent and waiting for staff, added, or declined.
enum TopupStatus { pending, done, declined }

/// One wallet top-up. The screens only read [amount], [method], [status]
/// and [reason]; nothing is computed from it.
@immutable
class WalletTopup {
  const WalletTopup({
    required this.id,
    required this.amount,
    required this.method,
    required this.sentAt,
    this.status = TopupStatus.pending,
    this.reviewedAt,
    this.reason,
    this.receipt,
    this.receiptName,
  });

  /// "TX-20481".
  final String id;

  /// EGP.
  final int amount;
  final TopupMethod method;
  final DateTime sentAt;
  final TopupStatus status;

  /// When staff added or declined it.
  final DateTime? reviewedAt;

  /// Why it was declined, if staff said.
  final Tr? reason;

  /// The uploaded receipt photo (null for the seeded mocks).
  final Uint8List? receipt;
  final String? receiptName;

  WalletTopup _reviewed(TopupStatus next, {Tr? reason}) => WalletTopup(
    id: id,
    amount: amount,
    method: method,
    sentAt: sentAt,
    status: next,
    reviewedAt: DateTime.now(),
    reason: reason,
    receipt: receipt,
    receiptName: receiptName,
  );
}

/// A row in the wallet's activity: a rental paid from the wallet or a top-up.
sealed class WalletItem {
  const WalletItem();
  DateTime get at;
}

class WalletRental extends WalletItem {
  const WalletRental(this.trip, this.id);

  final FinishedTrip trip;

  /// Mock transaction number ("TX-20477").
  final String id;

  @override
  DateTime get at => trip.endedAt;
}

class WalletTopupItem extends WalletItem {
  const WalletTopupItem(this.topup);

  final WalletTopup topup;

  @override
  DateTime get at => topup.sentAt;
}

/// The wallet: balance (kept on [RentalSession.balance], which rentals
/// charge), the top-ups, and the rentals from [RentalSession.history].
/// Nothing is sent anywhere; staff review is simulated from 🧪 Test.
class WalletStore extends ChangeNotifier {
  WalletStore({required this.session, List<WalletTopup> topups = const []})
    : _topups = List.of(topups) {
    session.addListener(notifyListeners);
  }

  final RentalSession session;
  final List<WalletTopup> _topups;
  int _nextId = 20482;
  bool _submitting = false;
  bool get isSubmitting => _submitting;

  @override
  void dispose() {
    session.removeListener(notifyListeners);
    super.dispose();
  }

  /// EGP.
  double get balance => session.balance;

  /// Lowest balance that lets the user rent (config value).
  double get minBalance => mockMinBalance;

  bool get belowMinimum => balance < minBalance;

  /// Newest first.
  List<WalletTopup> get topups => List.unmodifiable(
    [..._topups]..sort((a, b) => b.sentAt.compareTo(a.sentAt)),
  );

  /// The newest top-up still waiting for review (the amber banner on /wallet).
  WalletTopup? get pending {
    for (final t in topups) {
      if (t.status == TopupStatus.pending) return t;
    }
    return null;
  }

  WalletTopup? byId(String? id) => _topups.where((t) => t.id == id).firstOrNull;

  /// Rentals and top-ups, newest first.
  List<WalletItem> get items {
    final trips = session.history;
    return [
      for (final (i, trip) in trips.indexed)
        WalletRental(trip, 'TX-${20477 - i * 3}'),
      for (final t in _topups) WalletTopupItem(t),
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// No money and nothing has happened yet (the empty wallet).
  bool get isEmpty => balance <= 0 && items.isEmpty;

  /// "ابعت للمراجعة": a new pending top-up with the receipt photo.
  Future<WalletTopup> submit(
    TopupRequest request, {
    Uint8List? receipt,
    String? receiptName,
  }) async {
    if (_submitting) throw StateError('A top-up is already being submitted');
    if (request.amount <= 0) {
      throw ArgumentError.value(request.amount, 'amount');
    }
    if (receipt == null || receipt.isEmpty) {
      throw ArgumentError('Receipt photo is required');
    }
    _submitting = true;
    notifyListeners();
    try {
      await Future<void>.value();
      final t = WalletTopup(
        id: 'TX-${_nextId++}',
        amount: request.amount,
        method: request.method,
        sentAt: DateTime.now(),
        receipt: receipt,
        receiptName: receiptName,
      );
      _topups.add(t);
      notifyListeners();
      return t;
    } finally {
      _submitting = false;
      notifyListeners();
    }
  }

  /// Staff added it: the amount goes on the balance and the user is told.
  WalletTopup? approve(String id) {
    final t = byId(id);
    if (t == null || t.status != TopupStatus.pending) return null;
    final done = _replace(t, t._reviewed(TopupStatus.done));
    session.setBalance(session.balance + t.amount);
    NotificationService.shared.walletTopupDone(amount: t.amount, topupId: t.id);
    return done;
  }

  /// Staff declined it ([reason] optional); nothing is taken.
  WalletTopup? decline(String id, {Tr? reason}) {
    final t = byId(id);
    if (t == null || t.status != TopupStatus.pending) return null;
    final declined = _replace(
      t,
      t._reviewed(TopupStatus.declined, reason: reason),
    );
    NotificationService.shared.walletTopupDeclined(
      amount: t.amount,
      topupId: t.id,
    );
    return declined;
  }

  WalletTopup _replace(WalletTopup old, WalletTopup next) {
    _topups[_topups.indexOf(old)] = next;
    notifyListeners();
    return next;
  }

  /// Debug only: no balance, no top-ups, no trips (the empty wallet).
  void debugEmpty() {
    _topups.clear();
    session.debugSetHistory(const []);
    session.setBalance(0);
  }

  /// Tests: back to the seeded top-ups.
  @visibleForTesting
  void debugReset() {
    _topups
      ..clear()
      ..addAll(_seedTopups());
    notifyListeners();
  }

  /// Debug only: balance under [minBalance] so scan shows the sheet.
  void debugBelowMinimum() => session.setBalance(minBalance / 2);
}

/// Seeded top-ups so /wallet and its history have something to show.
List<WalletTopup> _seedTopups() {
  final now = DateTime.now();
  DateTime daysAgo(int d, int h, int m) =>
      DateTime(now.year, now.month, now.day - d, h, m);
  return [
    WalletTopup(
      id: 'TX-20481',
      amount: 100,
      method: TopupMethod.vodafoneCash,
      sentAt: now.subtract(const Duration(minutes: 3)),
    ),
    WalletTopup(
      id: 'TX-20469',
      amount: 100,
      method: TopupMethod.vodafoneCash,
      sentAt: daysAgo(2, 19, 31),
      status: TopupStatus.done,
      reviewedAt: daysAgo(2, 19, 38),
    ),
    WalletTopup(
      id: 'TX-20455',
      amount: 100,
      method: TopupMethod.vodafoneCash,
      sentAt: daysAgo(4, 12, 10),
      status: TopupStatus.declined,
      reviewedAt: daysAgo(4, 12, 40),
      reason: const Tr(
        'المبلغ اللي في الإيصال مش مطابق',
        "The amount on the receipt doesn't match",
      ),
    ),
    WalletTopup(
      id: 'TX-20391',
      amount: 200,
      method: TopupMethod.instaPay,
      sentAt: daysAgo(18, 16, 5),
      status: TopupStatus.done,
      reviewedAt: daysAgo(18, 16, 9),
    ),
  ];
}

/// The one wallet the screens read.
final walletStore = WalletStore(session: rentalSession, topups: _seedTopups());
