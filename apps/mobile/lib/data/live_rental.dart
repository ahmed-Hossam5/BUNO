import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/buno_locale.dart';
import 'notification_service.dart';
import 'repositories.dart';
import 'widget_bridge.dart';

/// The running rental outside the app: a Live Activity on iOS 16.1+ (lock
/// screen card and Dynamic Island, from the BunoWidgets extension) and an
/// ongoing lock-screen notification with a live chronometer on Android.
///
/// The iOS side goes through the `buno/live_activity` channel in
/// AppDelegate, which hands the text to ActivityKit directly, so it needs no
/// App Group (and works with a free Apple account).
class LiveRental {
  LiveRental._();

  static final shared = LiveRental._();

  static const _channel = MethodChannel('buno/live_activity');

  /// Debug "Start fake rental": a rental shown outside the app only.
  DateTime? _fakeStart;
  DateTime? get fakeStart => _fakeStart;

  static bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Shows the rental (picked up [startedAt], unit [unitId] from
  /// [stationName]) until [end].
  Future<void> start({required DateTime startedAt, required String unitId, required Tr stationName}) async {
    final title = tr('معاك بونو', 'Buno with you');
    final subtitle = tr('من ${stationName.ar} · $unitId', 'From ${stationName.en} · $unitId');
    final returnLabel = tr('أقرب مكان للإرجاع:', 'Nearest return spot:');
    final ret = Repos.stations.nearestReturn();
    final returnPlace = ret == null
        ? '—'
        : '${shortStationName(ret.names).text} · ${tr('${ret.walkMinutes} د', '${ret.walkMinutes} min')}';
    if (_ios) {
      try {
        await _channel.invokeMethod<bool>('start', {
          'unitId': unitId,
          'startedAt': startedAt.millisecondsSinceEpoch / 1000,
          'title': title,
          'subtitle': subtitle,
          'returnLabel': returnLabel,
          'returnPlace': returnPlace,
          'cost': tr('[السعر]', '[Price]'),
          'rtl': !BunoLocale.isEnglish,
        });
      } catch (e) {
        debugPrint('LiveRental.start: $e');
      }
    } else if (_android) {
      await NotificationService.shared.showOngoingRental(
        startedAt: startedAt,
        title: title,
        body: '$returnLabel $returnPlace',
      );
    }
  }

  /// Removes the Live Activity / ongoing notification.
  Future<void> end() async {
    if (_ios) {
      try {
        await _channel.invokeMethod<bool>('end');
      } catch (e) {
        debugPrint('LiveRental.end: $e');
      }
    } else if (_android) {
      await NotificationService.shared.cancelOngoingRental();
    }
  }

  /// Debug: a rental that started 24:10 ago (like N2), shown on the lock
  /// screen and in the widgets without touching the real rental.
  Future<void> startFake() async {
    final station = Repos.stations.all.first;
    _fakeStart = DateTime.now().subtract(const Duration(minutes: 24, seconds: 10));
    await start(startedAt: _fakeStart!, unitId: 'PB-0417', stationName: station.names);
    await WidgetBridge.shared.push();
  }

  Future<void> endFake() async {
    _fakeStart = null;
    await end();
    await WidgetBridge.shared.push();
  }
}
