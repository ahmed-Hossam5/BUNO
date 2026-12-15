import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../app_routes.dart';
import '../l10n/buno_locale.dart';
import '../screens/home/home_card.dart' show HomeCalm;
import '../theme/buno_tokens.dart';
import 'mock_rental.dart';
import 'mock_settings.dart';
import 'notification_store.dart';
import 'phone_battery.dart';
import 'live_rental.dart';
import 'repositories.dart';

/// Local notifications (no backend yet): one method per type. Each one
/// shows the system notification and saves it in [NotificationStore], so
/// /notifications lists everything that fired.
///
/// [init] (from `main`) sets up the plugin, the "buno_main" channel and the
/// automatic triggers: the phone dropping below 20%, a rental starting
/// (plus the 1-hour reminder) and a return. Until then, and in tests, the
/// methods only add to the in-app list.
class NotificationService {
  NotificationService._();

  static final shared = NotificationService._();

  /// Lets a notification tap navigate from outside the widget tree.
  static final navigatorKey = GlobalKey<NavigatorState>();

  static const channelId = 'buno_main';

  /// Android: the ongoing rental notification (quiet, can't be swiped).
  static const rentalChannelId = 'buno_rental';
  static const ongoingRentalId = 600002;

  /// Below this the phone notification fires (once per drop).
  static const lowBatteryBelow = 20;

  /// The rental reminder comes this long after pickup.
  static const reminderAfter = Duration(minutes: 60);

  /// Fixed id so the reminder can be cancelled on return.
  static const reminderId = 600001;

  static const _askedKey = 'buno.notifications.asked';

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  NotificationStore get _store => NotificationStore.shared;

  /// A tap that launched the app; home opens it once it is up.
  String? _pendingPayload;

  /// Fires the low-battery notification again only after the phone was
  /// back at [lowBatteryBelow] or more.
  bool _lowArmed = true;
  RentalState _lastRental = RentalState.idle;
  Timer? _reminderTimer;

  bool get isReady => _ready;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tz_data.initializeTimeZones();
      // tz.local stays UTC: scheduling uses absolute instants, so the
      // device zone doesn't change when the reminder fires.
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_buno'),
          // Asked later, on home ([askPermissionOnce]), not at launch.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (r) => _open(r.payload),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            channelId,
            'Buno',
            description: 'Rentals, returns, battery and wallet',
            importance: Importance.high,
          ));
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            rentalChannelId,
            'Buno rental',
            description: 'The running rental, with its timer',
            importance: Importance.low,
            playSound: false,
            enableVibration: false,
          ));
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        _pendingPayload = launch!.notificationResponse?.payload;
      }
      _ready = true;
    } catch (e) {
      debugPrint('NotificationService.init: $e');
    }
    _lastRental = rentalSession.state;
    rentalSession.addListener(_onRental);
    PhoneBattery.shared.addListener(_onBattery);
  }

  /// Asks for permission the first time home opens (after login), once.
  Future<void> askPermissionOnce() async {
    if (!_ready) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_askedKey) ?? false) return;
      await prefs.setBool(_askedKey, true);
      await requestPermission();
    } catch (e) {
      debugPrint('NotificationService.askPermissionOnce: $e');
    }
  }

  /// Android 13+: POST_NOTIFICATIONS. iOS: alert, sound and badge.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) return await ios.requestPermissions(alert: true, sound: true, badge: true) ?? false;
    return false;
  }

  /// Opens a notification tap that launched the app (called by home).
  void openPendingLaunch() {
    final p = _pendingPayload;
    _pendingPayload = null;
    if (p != null) _open(p);
  }

  // ── The seven types ──────────────────────────────────────────────────

  /// "موبايلك 18%" · nearest station, walk and ready units.
  Future<void> lowPhoneBattery({
    required int percent,
    required Tr stationName,
    required int walkMin,
    required int ready,
  }) {
    final short = shortStationName(stationName);
    return _fire(
      NoticeKind.lowPhoneBattery,
      title: Tr('موبايلك $percent%', 'Your phone is at $percent%'),
      body: Tr('أقرب محطة: ${short.ar} · $walkMin د مشي · $ready جاهزين',
          'Nearest station: ${short.en} · $walkMin min walk · $ready ready'),
    );
  }

  /// "خدت بونو" · unit id and station.
  Future<void> rentalStarted({required String powerBankId, required Tr stationName}) => _fire(
        NoticeKind.rentalStarted,
        title: const Tr('خدت بونو', 'You took a Buno'),
        body: Tr('$powerBankId من ${stationName.ar}. اشحن وانت ماشي.',
            '$powerBankId from ${stationName.en}. Charge on the go.'),
      );

  /// "بقالك ساعة معاك بونو". Shown now, or [at] a later time (scheduled).
  /// Prices stay placeholders.
  Future<void> rentalReminder({Duration duration = reminderAfter, String cost = '[السعر]', DateTime? at}) {
    final hours = duration.inHours;
    final title = hours <= 1
        ? const Tr('بقالك ساعة معاك بونو', "You've had Buno for an hour")
        : Tr('بقالك $hours ساعات معاك بونو', "You've had Buno for $hours hours");
    return _fire(
      NoticeKind.rentalReminder,
      id: reminderId,
      at: at,
      title: title,
      body: Tr('التكلفة لحد دلوقتي $cost. رجّعه في أي محطة فيها مكان.',
          'Cost so far ${_costEn(cost)}. Return it to any station with a free bay.'),
    );
  }

  /// "بونو اللي معاك قرب يخلص".
  Future<void> powerBankLow({required int percent}) => _fire(
        NoticeKind.powerBankLow,
        title: const Tr('بونو اللي معاك قرب يخلص', 'Your Buno is almost empty'),
        body: Tr('فاضل فيه $percent%. بدّله من أقرب محطة.', '$percent% left. Swap it at the nearest station.'),
      );

  /// "رجّعت بونو بنجاح" · trip length and the (placeholder) cost.
  Future<void> returnSuccess({required Duration duration, String cost = '[السعر]'}) {
    final d = '${duration.inHours}:${(duration.inMinutes % 60).toString().padLeft(2, '0')}';
    return _fire(
      NoticeKind.returnSuccess,
      title: const Tr('رجّعت بونو بنجاح', 'Buno returned'),
      body: Tr('المدة $d س · اتخصم $cost من محفظتك.', 'Time $d h · ${_costEn(cost)} taken from your wallet.'),
    );
  }

  /// "رصيدك قليل".
  Future<void> walletLow() => _fire(
        NoticeKind.walletLow,
        title: const Tr('رصيدك قليل', 'Low balance'),
        body: const Tr('اشحن بفودافون كاش أو InstaPay قبل الرحلة الجاية.',
            'Top up with Vodafone Cash or InstaPay before your next trip.'),
      );

  /// "اتضاف لرصيدك" · a top-up was approved; a tap opens /topup/done.
  Future<void> walletTopupDone({required int amount, required String topupId}) => _fire(
        NoticeKind.walletTopupDone,
        stationCode: topupId,
        title: const Tr('اتضاف لرصيدك', 'Added to your balance'),
        body: Tr('اتضاف $amount جنيه لمحفظتك. خد بونو دلوقتي.', '$amount EGP was added to your wallet. Grab a Buno now.'),
      );

  /// "الشحن متقبلش" · a top-up was declined; a tap opens /topup/declined.
  Future<void> walletTopupDeclined({required int amount, required String topupId}) => _fire(
        NoticeKind.walletTopupDeclined,
        stationCode: topupId,
        title: const Tr('الشحن متقبلش', 'Top-up declined'),
        body: Tr('شحن $amount جنيه متقبلش، وماتخصمش حاجة من رصيدك.',
            "The $amount EGP top-up was declined. Nothing was taken from your balance."),
      );

  /// "المكتبة فيها بونو تاني"; a tap selects the station on home.
  Future<void> favoriteStationAvailable({required Tr stationName, required int ready, String? stationCode}) {
    final short = shortStationName(stationName);
    return _fire(
      NoticeKind.favoriteStationAvailable,
      stationCode: stationCode,
      title: Tr('${short.ar} فيها بونو تاني', '${short.en} has Buno again'),
      body: Tr('محطتك المفضلة بقى فيها $ready جاهزين.', 'Your favourite station has $ready ready now.'),
    );
  }

  /// Schedules the reminder [after] from now (60 min after pickup; 10 s
  /// from the test screen). Replaces any earlier one.
  Future<void> scheduleRentalReminder({Duration after = reminderAfter, Duration? rentedFor}) async {
    await cancelRentalReminder();
    final at = DateTime.now().add(after);
    await rentalReminder(duration: rentedFor ?? after, at: at);
    // The saved notice is hidden until [at]; show it in the list then.
    _reminderTimer = Timer(after, _store.refresh);
  }

  /// On return: drops the scheduled reminder and its saved notice.
  Future<void> cancelRentalReminder() async {
    _reminderTimer?.cancel();
    _reminderTimer = null;
    final pending = _store.allIncludingScheduled.where((n) => n.id == reminderId && n.at.isAfter(DateTime.now()));
    if (pending.isNotEmpty) _store.remove(reminderId);
    if (_ready) await _plugin.cancel(id: reminderId);
  }

  /// Removes every notification from the system tray, pending ones too.
  Future<void> cancelAllSystem() async {
    _reminderTimer?.cancel();
    if (_ready) await _plugin.cancelAll();
  }

  /// Android: the rental as a quiet ongoing notification, visible on the
  /// lock screen, its chronometer counting from [startedAt], with "رجّع".
  Future<void> showOngoingRental({required DateTime startedAt, required String title, required String body}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: ongoingRentalId,
        title: title,
        body: body,
        payload: '${NoticeKind.rentalStarted.name}||0',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            rentalChannelId,
            'Buno rental',
            channelDescription: 'The running rental, with its timer',
            importance: Importance.low,
            priority: Priority.low,
            icon: 'ic_stat_buno',
            color: HomeCalm.returnBlue,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            showWhen: true,
            when: startedAt.millisecondsSinceEpoch,
            usesChronometer: true,
            visibility: NotificationVisibility.public,
            category: AndroidNotificationCategory.status,
            actions: [
              AndroidNotificationAction('return', tr('رجّع', 'Return'), showsUserInterface: true),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint('NotificationService.showOngoingRental: $e');
    }
  }

  Future<void> cancelOngoingRental() async {
    if (_ready) await _plugin.cancel(id: ongoingRentalId);
  }

  // ── Automatic triggers ───────────────────────────────────────────────

  void _onBattery() {
    final r = PhoneBattery.shared.reading;
    final p = r.percent;
    if (p == null) return;
    if (p >= lowBatteryBelow) {
      _lowArmed = true;
      return;
    }
    if (r.charging || !_lowArmed) return;
    _lowArmed = false;
    if (!MockSettings.lowBatteryAlert.value) return;
    final station = Repos.stations.nearestReady();
    if (station == null) return;
    lowPhoneBattery(percent: p, stationName: station.names, walkMin: station.walkMinutes, ready: station.readyCount);
  }

  void _onRental() {
    final s = rentalSession.state;
    final was = _lastRental;
    _lastRental = s;
    if (s == was) return;
    if (s == RentalState.active) {
      final station = rentalSession.station;
      if (station != null) {
        final unit = rentalSession.unit?.id ?? 'PB';
        rentalStarted(powerBankId: unit, stationName: station.names);
        LiveRental.shared.start(
          startedAt: rentalSession.startedAt ?? DateTime.now(),
          unitId: unit,
          stationName: station.names,
        );
      }
      if (MockSettings.hourReminder.value) scheduleRentalReminder();
    } else if (was == RentalState.active) {
      cancelRentalReminder();
      LiveRental.shared.end();
      if (s == RentalState.returned) {
        returnSuccess(duration: rentalSession.duration ?? Duration.zero);
        if (rentalSession.balance < mockMinBalance) walletLow();
      }
    }
  }

  // ── Plumbing ─────────────────────────────────────────────────────────

  Future<void> _fire(
    NoticeKind kind, {
    required Tr title,
    required Tr body,
    int? id,
    DateTime? at,
    String? stationCode,
  }) async {
    final notice = BunoNotice(
      id: id ?? _store.nextId(),
      kind: kind,
      title: title,
      body: body,
      at: at ?? DateTime.now(),
      stationCode: stationCode,
    );
    _store.add(notice);
    if (!_ready) return;
    final payload = '${kind.name}|${stationCode ?? ''}|${notice.id}';
    final details = NotificationDetails(
      android: const AndroidNotificationDetails(
        channelId,
        'Buno',
        channelDescription: 'Rentals, returns, battery and wallet',
        importance: Importance.high,
        priority: Priority.high,
        icon: 'ic_stat_buno',
        color: BunoColors.primary,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentSound: true,
        presentBadge: true,
      ),
    );
    try {
      if (at != null && at.isAfter(DateTime.now())) {
        await _plugin.zonedSchedule(
          id: notice.id,
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: details,
          // Exact alarms need an extra permission on Android 14+.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title.text,
          body: body.text,
          payload: payload,
        );
      } else {
        await _plugin.show(
          id: notice.id,
          title: title.text,
          body: body.text,
          notificationDetails: details,
          payload: payload,
        );
      }
    } catch (e) {
      debugPrint('NotificationService._fire: $e');
    }
  }

  /// Tap: battery / rental / return → home; wallet → wallet (a reviewed
  /// top-up opens its done / declined screen on top); favourite → home
  /// with that station selected.
  void _open(String? payload, [NavigatorState? navigator]) {
    if (payload == null) return;
    final parts = payload.split('|');
    final kind = NoticeKind.values.where((k) => k.name == parts.first).firstOrNull;
    final code = parts.length > 1 && parts[1].isNotEmpty ? parts[1] : null;
    final id = parts.length > 2 ? int.tryParse(parts[2]) : null;
    if (id != null) _store.markRead(id);
    final nav = navigator ?? navigatorKey.currentState;
    if (nav == null || kind == null) {
      _pendingPayload = payload;
      return;
    }
    if (kind == NoticeKind.walletLow) {
      nav.pushNamedAndRemoveUntil(AppRoutes.wallet, (_) => false);
    } else if (kind == NoticeKind.walletTopupDone || kind == NoticeKind.walletTopupDeclined) {
      // The top-up's id rides in the station-code slot.
      nav.pushNamedAndRemoveUntil(AppRoutes.wallet, (_) => false);
      nav.pushNamed(
        kind == NoticeKind.walletTopupDone ? AppRoutes.topupDone : AppRoutes.topupDeclined,
        arguments: code,
      );
    } else {
      // Station notices open الخريطة on the station; the rest الرئيسية.
      final station = kind == NoticeKind.favoriteStationAvailable;
      nav.pushNamedAndRemoveUntil(
        station ? AppRoutes.map : AppRoutes.home,
        (_) => false,
        arguments: station ? code : null,
      );
    }
  }

  /// Opens what a tapped in-app notice points to (same as a system tap).
  void openNotice(BunoNotice n, NavigatorState navigator) =>
      _open('${n.kind.name}|${n.stationCode ?? ''}|${n.id}', navigator);

  static String _costEn(String cost) => cost == '[السعر]' ? '[Price]' : cost;
}

/// "محطة التحرير" → "التحرير", "Tahrir Station" → "Tahrir".
Tr shortStationName(Tr name) => Tr(
      name.ar.replaceFirst(RegExp(r'^محطة\s+'), ''),
      name.en.replaceFirst(RegExp(r'\s+Station$'), ''),
    );
