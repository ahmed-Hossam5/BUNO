import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../data/live_rental.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_topup.dart';
import '../../data/mock_wallet.dart';
import '../../data/notification_service.dart';
import '../../data/notification_store.dart';
import '../../data/repositories.dart';
import '../../data/widget_bridge.dart';
import '../../app_routes.dart';
import '../shell/main_shell.dart' show HomeDebugState;
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_title_bar.dart';
import '../auth/auth_scaffold.dart' show showBunoToast;

/// Debug only (/notifications/test, from /profile's 🧪 row): fires each
/// notification type for real (system banner + in-app list), all of them
/// 3 s apart, the rental reminder in 10 s, or clears everything. Also
/// drives the lock screen and widgets: a fake rental (Live Activity /
/// ongoing notification), a widget refresh and a fake battery.
/// "Wallet" sets the wallet states (empty, pending, approve, decline,
/// below minimum). "Home states" opens each home card state ([HomeDebugState]): on
/// الخريطة, or الرئيسية for Renting.
/// A developer tool, so the labels stay in English.
class TestNotificationsScreen extends StatefulWidget {
  const TestNotificationsScreen({super.key});

  @override
  State<TestNotificationsScreen> createState() =>
      _TestNotificationsScreenState();
}

class _TestNotificationsScreenState extends State<TestNotificationsScreen> {
  static const _gap = 3;
  Timer? _fireAll;

  NotificationService get _svc => NotificationService.shared;
  Station get _station =>
      Repos.stations.nearestReady() ?? Repos.stations.all.first;

  List<(String, Future<void> Function())> get _types => [
    (
      '1 · Low phone battery',
      () => _svc.lowPhoneBattery(
        percent: 18,
        stationName: _station.names,
        walkMin: _station.walkMinutes,
        ready: _station.readyCount,
      ),
    ),
    (
      '2 · Rental started',
      () => _svc.rentalStarted(
        powerBankId: 'PB-0417',
        stationName: _station.names,
      ),
    ),
    ('3 · Rental reminder (1 h)', () => _svc.rentalReminder()),
    ('4 · Power bank low', () => _svc.powerBankLow(percent: 15)),
    (
      '5 · Return success',
      () => _svc.returnSuccess(duration: const Duration(hours: 1, minutes: 12)),
    ),
    ('6 · Wallet low', () => _svc.walletLow()),
    (
      '7 · Favourite station available',
      () => _svc.favoriteStationAvailable(
        stationName: const Tr('المكتبة', 'The library'),
        ready: 3,
        stationCode: _station.code,
      ),
    ),
    (
      '8 · Top-up added',
      () => _svc.walletTopupDone(amount: 100, topupId: 'TX-20469'),
    ),
    (
      '9 · Top-up declined',
      () => _svc.walletTopupDeclined(amount: 100, topupId: 'TX-20455'),
    ),
  ];

  /// Wallet states (Buno-Wallet W1–W10). Approve / decline act on the
  /// newest pending top-up and fire its notification.
  List<(String, VoidCallback)> get _walletActions => [
    (
      'Empty wallet',
      () {
        walletStore.debugEmpty();
        _toast('Wallet emptied: open المحفظة');
      },
    ),
    (
      'Add pending top-up',
      () async {
        await walletStore.submit(
          const TopupRequest(amount: 100, method: TopupMethod.vodafoneCash),
          receipt: Uint8List.fromList([1]),
        );
        _toast('Pending 100 EGP top-up added');
      },
    ),
    (
      'Approve pending → Done',
      () {
        final p = walletStore.pending;
        _toast(
          p == null
              ? 'No pending top-up'
              : (walletStore.approve(p.id), 'Approved ${p.id}').$2,
        );
      },
    ),
    (
      'Decline pending',
      () {
        final p = walletStore.pending;
        _toast(
          p == null
              ? 'No pending top-up'
              : (walletStore.decline(p.id), 'Declined ${p.id}').$2,
        );
      },
    ),
    (
      'Set balance below minimum (scan → sheet)',
      () {
        walletStore.debugBelowMinimum();
        _toast('Balance below minimum: tap scan');
      },
    ),
  ];

  @override
  void dispose() {
    _fireAll?.cancel();
    super.dispose();
  }

  void _toast(String text) => showBunoToast(context, text);

  void _startFireAll() {
    _fireAll?.cancel();
    final types = _types;
    var i = 0;
    types[i++].$2();
    _fireAll = Timer.periodic(const Duration(seconds: _gap), (t) {
      if (i >= types.length) return t.cancel();
      types[i++].$2();
    });
    _toast('Firing ${types.length} notifications, $_gap s apart');
  }

  Future<void> _scheduleReminder() async {
    await _svc.scheduleRentalReminder(
      after: const Duration(seconds: 10),
      rentedFor: NotificationService.reminderAfter,
    );
    _toast('Reminder in 10 seconds');
  }

  Future<void> _clearAll() async {
    _fireAll?.cancel();
    await _svc.cancelAllSystem();
    NotificationStore.shared.clear();
    _toast('Cleared');
  }

  Future<void> _permission() async {
    final ok = await _svc.requestPermission();
    _toast(
      _svc.isReady
          ? (ok ? 'Permission granted' : 'Permission not granted')
          : 'Plugin not ready',
    );
  }

  static List<List<T>> _pairs<T>(List<T> items) => [
    for (var i = 0; i < items.length; i += 2)
      items.sublist(i, i + 2 > items.length ? items.length : i + 2),
  ];

  Widget _section(String title) => Text(
    title,
    textDirection: TextDirection.ltr,
    style: BunoType.bodySm.copyWith(
      color: BunoDark.text_secondary,
      fontWeight: FontWeight.w600,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BunoTitleBar('🧪 Test'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: BunoSpace.s3),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(BunoSpace.s4),
                      decoration: BoxDecoration(
                        color: BunoColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(BunoRadius.md),
                        border: Border.all(
                          color: BunoColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        'Lock the phone or go to home screen to see the notification banner.',
                        textDirection: TextDirection.ltr,
                        style: BunoType.bodySm.copyWith(
                          color: BunoColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    Text(
                      _svc.isReady
                          ? 'Plugin ready'
                          : 'Plugin not initialised (in-app list only)',
                      textDirection: TextDirection.ltr,
                      style: BunoType.caption.copyWith(
                        color: BunoDark.text_secondary,
                      ),
                    ),
                    const SizedBox(height: BunoSpace.s5),
                    _section('Home states'),
                    const SizedBox(height: BunoSpace.s2),
                    for (final pair in _pairs(HomeDebugState.values)) ...[
                      Row(
                        children: [
                          for (final (i, state) in pair.indexed) ...[
                            if (i > 0) const SizedBox(width: BunoSpace.s2),
                            Expanded(
                              child: BunoSecondaryButton(
                                label: state.label,
                                compact: true,
                                onPressed: () => Navigator.of(context)
                                    .pushNamedAndRemoveUntil(
                                      AppRoutes.home,
                                      (_) => false,
                                      arguments: state,
                                    ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: BunoSpace.s2),
                    ],
                    const SizedBox(height: BunoSpace.s3),
                    _section('Notifications'),
                    const SizedBox(height: BunoSpace.s2),
                    for (final (label, fire) in _types) ...[
                      BunoSecondaryButton(
                        label: label,
                        onPressed: () => fire(),
                      ),
                      const SizedBox(height: BunoSpace.s2),
                    ],
                    const SizedBox(height: BunoSpace.s3),
                    BunoSecondaryButton(
                      label: 'Schedule reminder in 10 seconds',
                      onPressed: _scheduleReminder,
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    BunoSecondaryButton(
                      label: 'Ask for permission again',
                      onPressed: _permission,
                    ),
                    const SizedBox(height: BunoSpace.s3),
                    _section('Wallet'),
                    const SizedBox(height: BunoSpace.s2),
                    for (final (label, run) in _walletActions) ...[
                      BunoSecondaryButton(label: label, onPressed: run),
                      const SizedBox(height: BunoSpace.s2),
                    ],
                    const SizedBox(height: BunoSpace.s5),
                    Text(
                      'Lock screen & widgets',
                      textDirection: TextDirection.ltr,
                      style: BunoType.bodySm.copyWith(
                        color: BunoDark.text_secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    BunoSecondaryButton(
                      label:
                          'Start fake rental (Live Activity / ongoing notification)',
                      onPressed: () async {
                        await LiveRental.shared.startFake();
                        _toast('Fake rental started: lock the phone');
                      },
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    BunoSecondaryButton(
                      label: 'End fake rental',
                      onPressed: () async {
                        await LiveRental.shared.endFake();
                        _toast('Fake rental ended');
                      },
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    BunoSecondaryButton(
                      label: 'Push mock data to widgets',
                      onPressed: () async {
                        await WidgetBridge.shared.push();
                        _toast(
                          WidgetBridge.shared.isReady
                              ? 'Widgets updated'
                              : 'Widgets not available here',
                        );
                      },
                    ),
                    const SizedBox(height: BunoSpace.s2),
                    Row(
                      children: [
                        for (final (i, p) in const [
                          15,
                          38,
                          80,
                          null,
                        ].indexed) ...[
                          if (i > 0) const SizedBox(width: BunoSpace.s2),
                          Expanded(
                            child: BunoSecondaryButton(
                              label: p == null ? 'Real' : '$p%',
                              compact: true,
                              onPressed: () async {
                                WidgetBridge.shared.debugBattery = p;
                                await WidgetBridge.shared.push();
                                _toast(
                                  p == null
                                      ? 'Widgets: real battery'
                                      : 'Widgets: battery $p%',
                                );
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: BunoSpace.s5),
                    BunoSecondaryButton(
                      label: 'Clear all',
                      iconColor: BunoColors.error,
                      onPressed: _clearAll,
                    ),
                  ],
                ),
              ),
              BunoPrimaryButton(
                label: 'Fire all (3 sec apart)',
                onPressed: _startFireAll,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
