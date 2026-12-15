import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/buno_locale.dart';

/// The notification types Buno sends. Each has its own icon colour on
/// /notifications and its own tab ([category]).
enum NoticeKind {
  lowPhoneBattery(NoticeCategory.stations),
  rentalStarted(NoticeCategory.trips),
  rentalReminder(NoticeCategory.trips),
  powerBankLow(NoticeCategory.trips),
  returnSuccess(NoticeCategory.trips),
  walletLow(NoticeCategory.wallet),
  walletTopupDone(NoticeCategory.wallet),
  walletTopupDeclined(NoticeCategory.wallet),
  favoriteStationAvailable(NoticeCategory.stations);

  const NoticeKind(this.category);
  final NoticeCategory category;
}

/// Filter chips on /notifications (الكل is "no filter").
enum NoticeCategory {
  trips(Tr('الرحلات', 'Trips')),
  wallet(Tr('المحفظة', 'Wallet')),
  stations(Tr('المحطات', 'Stations'));

  const NoticeCategory(this._label);
  final Tr _label;
  String get label => _label.text;
}

/// One notification in the in-app list. Title and body are kept in both
/// languages so the list follows the language switch.
@immutable
class BunoNotice {
  const BunoNotice({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.read = false,
    this.stationCode,
  });

  final int id;
  final NoticeKind kind;
  final Tr title;
  final Tr body;

  /// When it fired. A scheduled notice (the 1-hour reminder) is saved with
  /// its future time and stays hidden until then.
  final DateTime at;
  final bool read;

  /// The station a tap selects on home (favourite available).
  final String? stationCode;

  BunoNotice copyWith({bool? read}) => BunoNotice(
        id: id, kind: kind, title: title, body: body, at: at, read: read ?? this.read, stationCode: stationCode);

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'tAr': title.ar,
        'tEn': title.en,
        'bAr': body.ar,
        'bEn': body.en,
        'at': at.millisecondsSinceEpoch,
        'read': read,
        'station': stationCode,
      };

  static BunoNotice? fromJson(Map<String, Object?> j) {
    final kind = NoticeKind.values.where((k) => k.name == j['kind']).firstOrNull;
    if (kind == null) return null;
    return BunoNotice(
      id: j['id'] as int,
      kind: kind,
      title: Tr(j['tAr'] as String, j['tEn'] as String),
      body: Tr(j['bAr'] as String, j['bEn'] as String),
      at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
      read: j['read'] as bool? ?? false,
      stationCode: j['station'] as String?,
    );
  }
}

/// "دلوقتي", "12 د", "3 س", "أمس", a weekday this week, else the date.
String noticeTimeLabel(DateTime at, DateTime now) {
  final diff = now.difference(at);
  if (diff.inMinutes < 1) return tr('دلوقتي', 'Now');
  if (diff.inMinutes < 60) return tr('${diff.inMinutes} د', '${diff.inMinutes} min');
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(at.year, at.month, at.day);
  final days = today.difference(day).inDays;
  if (days == 0) return tr('${diff.inHours} س', '${diff.inHours} h');
  if (days == 1) return tr('أمس', 'Yesterday');
  if (days < 7) return _weekdays[at.weekday - 1].text;
  return '${at.day}/${at.month}';
}

const _weekdays = [
  Tr('الاتنين', 'Monday'),
  Tr('التلات', 'Tuesday'),
  Tr('الأربع', 'Wednesday'),
  Tr('الخميس', 'Thursday'),
  Tr('الجمعة', 'Friday'),
  Tr('السبت', 'Saturday'),
  Tr('الحد', 'Sunday'),
];

/// Every notification Buno has shown, newest first, saved on the phone
/// (shared_preferences). Seeded with the N4 reference list on first run.
/// Until [load] runs (and in tests) it lives in memory only.
class NotificationStore extends ChangeNotifier {
  NotificationStore({DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _items = _seed(_clock());
  }

  /// The one list the app reads.
  static NotificationStore shared = NotificationStore();

  static const _key = 'buno.notifications.v1';

  final DateTime Function() _clock;
  late List<BunoNotice> _items;
  SharedPreferences? _prefs;

  DateTime get now => _clock();

  /// Shown ones (not scheduled for later), newest first.
  List<BunoNotice> get items {
    final now = _clock();
    return [for (final n in _items) if (!n.at.isAfter(now)) n]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// [items] plus the ones scheduled for later.
  List<BunoNotice> get allIncludingScheduled => List.unmodifiable(_items);

  bool get hasUnread => items.any((n) => !n.read);

  /// Reads the saved list; the first time, saves the seed.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _prefs = prefs;
      final raw = prefs.getString(_key);
      if (raw == null) {
        await _save();
      } else {
        _items = [
          for (final j in (jsonDecode(raw) as List).cast<Map<String, Object?>>()) ?BunoNotice.fromJson(j),
        ];
      }
      notifyListeners();
    } catch (e) {
      debugPrint('NotificationStore.load: $e');
    }
  }

  /// A new id (also used as the system notification id).
  int nextId() {
    var id = _clock().millisecondsSinceEpoch ~/ 1000 % 0x7FFFFFF;
    while (_items.any((n) => n.id == id)) {
      id++;
    }
    return id;
  }

  void add(BunoNotice n) {
    _items.removeWhere((e) => e.id == n.id);
    _items.add(n);
    _changed();
  }

  void remove(int id) {
    _items.removeWhere((n) => n.id == id);
    _changed();
  }

  void markRead(int id) {
    _items = [for (final n in _items) n.id == id ? n.copyWith(read: true) : n];
    _changed();
  }

  void markAllRead() {
    _items = [for (final n in _items) n.copyWith(read: true)];
    _changed();
  }

  void clear() {
    _items = [];
    _changed();
  }

  /// Test only: back to the seeded list.
  @visibleForTesting
  void debugReset() {
    _items = _seed(_clock());
    notifyListeners();
  }

  /// A scheduled notice reaching its time shows up in [items].
  void refresh() => notifyListeners();

  void _changed() {
    notifyListeners();
    _save();
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setString(_key, jsonEncode([for (final n in _items) n.toJson()]));
    } catch (e) {
      debugPrint('NotificationStore.save: $e');
    }
  }

  /// The N4_Notifications_Center list: four today, three before.
  static List<BunoNotice> _seed(DateTime now) {
    final yesterday = DateTime(now.year, now.month, now.day).subtract(const Duration(hours: 4));
    // Last Thursday (at least two days back, so it reads as a weekday).
    var thursday = DateTime(now.year, now.month, now.day, 18).subtract(const Duration(days: 2));
    while (thursday.weekday != DateTime.thursday) {
      thursday = thursday.subtract(const Duration(days: 1));
    }
    // Today's items can't go back past midnight.
    final midnight = DateTime(now.year, now.month, now.day);
    DateTime ago(Duration d) {
      final t = now.subtract(d);
      return t.isBefore(midnight) ? midnight : t;
    }

    return [
      BunoNotice(
        id: 1,
        kind: NoticeKind.lowPhoneBattery,
        title: const Tr('موبايلك 18%', 'Your phone is at 18%'),
        body: const Tr('أقرب محطة: التحرير · 3 د مشي · 4 جاهزين', 'Nearest station: Tahrir · 3 min walk · 4 ready'),
        at: now,
      ),
      BunoNotice(
        id: 2,
        kind: NoticeKind.rentalReminder,
        title: const Tr('بقالك ساعة معاك بونو', "You've had Buno for an hour"),
        body: const Tr('التكلفة لحد دلوقتي [السعر]. رجّعه في أي محطة فيها مكان.',
            'Cost so far [Price]. Return it to any station with a free bay.'),
        at: ago(const Duration(minutes: 12)),
      ),
      BunoNotice(
        id: 3,
        kind: NoticeKind.powerBankLow,
        title: const Tr('بونو اللي معاك قرب يخلص', 'Your Buno is almost empty'),
        body: const Tr('فاضل فيه 15%. بدّله من أقرب محطة.', '15% left. Swap it at the nearest station.'),
        at: ago(const Duration(minutes: 40)),
        read: true,
      ),
      BunoNotice(
        id: 4,
        kind: NoticeKind.rentalStarted,
        title: const Tr('خدت بونو', 'You took a Buno'),
        body: const Tr('PB-0417 من محطة التحرير. اشحن وانت ماشي.', 'PB-0417 from Tahrir Station. Charge on the go.'),
        at: ago(const Duration(hours: 1)),
        read: true,
      ),
      BunoNotice(
        id: 5,
        kind: NoticeKind.returnSuccess,
        title: const Tr('رجّعت بونو بنجاح', 'Buno returned'),
        body: const Tr('المدة 1:12 س · اتخصم [السعر] من محفظتك.', 'Time 1:12 h · [Price] taken from your wallet.'),
        at: yesterday,
        read: true,
      ),
      BunoNotice(
        id: 6,
        kind: NoticeKind.walletLow,
        title: const Tr('رصيدك قليل', 'Low balance'),
        body: const Tr('اشحن بفودافون كاش أو InstaPay قبل الرحلة الجاية.',
            'Top up with Vodafone Cash or InstaPay before your next trip.'),
        at: yesterday.subtract(const Duration(hours: 2)),
        read: true,
      ),
      BunoNotice(
        id: 7,
        kind: NoticeKind.favoriteStationAvailable,
        title: const Tr('المكتبة فيها بونو تاني', 'The library has Buno again'),
        body: const Tr('محطتك المفضلة بقى فيها 3 جاهزين.', 'Your favourite station has 3 ready now.'),
        at: thursday,
        read: true,
        stationCode: 'BUN-01',
      ),
    ];
  }
}
