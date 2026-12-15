import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../app_routes.dart';
import '../l10n/buno_locale.dart';
import 'live_rental.dart';
import 'mock_rental.dart';
import 'notification_service.dart';
import 'phone_battery.dart';
import 'repositories.dart';
import 'user_location.dart';

/// Feeds the home-screen and lock-screen widgets (iOS WidgetKit, Android
/// AppWidgets) through `home_widget`: battery, nearest station, return
/// spot and the running rental, as ready-to-show text in the app language.
///
/// Pushed on app open and resume, rental start/return, battery and
/// location changes, and language changes. Widget taps arrive as
/// `buno://home` or `buno://scan`.
///
/// iOS reads the data from the App Group [appGroupId]. With a free Apple
/// account the group is only signed for the Simulator, so on a real
/// iPhone the widgets show their built-in defaults.
class WidgetBridge with WidgetsBindingObserver {
  WidgetBridge._();

  static final shared = WidgetBridge._();

  static const appGroupId = 'group.com.buno.buno.buno';

  /// WidgetKit kinds (BunoWidgets extension).
  static const iosKinds = ['BunoBatteryWidget', 'BunoRentalWidget', 'BunoNearestWidget'];

  /// AppWidgetProviders (android/app/src/main/kotlin/com/buno/buno).
  static const androidProviders = [
    'com.buno.buno.BatteryWidgetProvider',
    'com.buno.buno.RentalWidgetProvider',
    'com.buno.buno.NearestWidgetProvider',
  ];

  bool _ready = false;
  Timer? _debounce;
  Uri? _pending;

  /// Debug "Set fake battery": shown in the widgets instead of the real
  /// reading; null = real.
  int? debugBattery;

  bool get isReady => _ready;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await HomeWidget.setAppGroupId(appGroupId);
      _pending = await HomeWidget.initiallyLaunchedFromHomeWidget();
      HomeWidget.widgetClicked.listen(_open);
      _ready = true;
    } catch (e) {
      debugPrint('WidgetBridge.init: $e');
      return;
    }
    for (final l in <Listenable>[PhoneBattery.shared, rentalSession, UserLocation.shared, BunoLocale.current]) {
      l.addListener(schedule);
    }
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed || state == AppLifecycleState.paused) schedule();
  }

  /// Pushes soon, once, however many changes come in.
  void schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), push);
  }

  /// Opens a widget tap that launched the app (called by home).
  void openPendingLaunch() {
    final uri = _pending;
    _pending = null;
    if (uri != null) _open(uri);
  }

  void _open(Uri? uri) {
    if (uri == null) return;
    final nav = NotificationService.navigatorKey.currentState;
    if (nav == null) {
      _pending = uri;
      return;
    }
    // Battery and rental widgets: الرئيسية; the scan button: the scanner on
    // top of it.
    nav.pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    if (uri.host == 'scan') nav.pushNamed(AppRoutes.scan);
  }

  /// What the widgets show, as text in the app language.
  static Map<String, Object> data({int? battery}) {
    final reading = PhoneBattery.shared.reading;
    final percent = battery ?? reading.percent;
    final near = Repos.stations.nearestReady() ?? Repos.stations.all.first;
    final ret = Repos.stations.nearestReturn();
    final fake = LiveRental.shared.fakeStart;
    final active = rentalSession.state == RentalState.active;
    final start = active ? rentalSession.startedAt : fake;
    final free = ret?.emptyCount ?? 0;
    String min(int m) => tr('$m د', '$m min');
    return {
      'rtl': !BunoLocale.isEnglish,
      'battery': percent?.toString() ?? '',
      'charging': reading.charging,
      'batteryLabel': tr('موبايلك', 'Your phone'),
      'nearestLabel': tr('أقرب محطة', 'Nearest station'),
      'nearestName': shortStationName(near.names).text,
      'nearestFull': near.name,
      'nearestWalk': min(near.walkMinutes),
      'nearestWalkLine': tr('${near.walkMinutes} د مشي', '${near.walkMinutes} min walk'),
      'nearestReady': tr('${near.readyCount} جاهزين', '${near.readyCount} ready'),
      'returnName': ret == null ? '—' : shortStationName(ret.names).text,
      'returnWalk': ret == null ? '' : min(ret.walkMinutes),
      'returnFree': tr('$free أماكن فاضية', '$free free bays'),
      'returnFreeShort': tr('$free فاضيين', '$free free'),
      'renting': start != null,
      'rentalStart': start?.millisecondsSinceEpoch.toString() ?? '',
      'rentalTitle': tr('معاك بونو', 'Buno with you'),
      'returnIn': tr('رجّعه في', 'Return it at'),
      'scanLabel': tr('امسح وخد بونو', 'Scan and take Buno'),
    };
  }

  /// Saves [data] and reloads every widget.
  Future<void> push() async {
    if (!_ready) return;
    try {
      for (final e in data(battery: debugBattery).entries) {
        await HomeWidget.saveWidgetData<Object>(e.key, e.value);
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        for (final kind in iosKinds) {
          await HomeWidget.updateWidget(iOSName: kind);
        }
      } else {
        for (final provider in androidProviders) {
          await HomeWidget.updateWidget(qualifiedAndroidName: provider);
        }
      }
    } catch (e) {
      debugPrint('WidgetBridge.push: $e');
    }
  }
}
