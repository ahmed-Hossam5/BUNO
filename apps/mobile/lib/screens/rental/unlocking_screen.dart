import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/repositories.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_empty_state.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_step_row.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../../l10n/buno_locale.dart';

/// /unlocking (reference 06_unlocking): the bay number and four stages that
/// complete in order while [rentalSession] goes unlocking → released. Back is
/// disabled; once the bay is open it moves on to /release. A debug-only link
/// simulates a stuck bay (reference 29_state_bay_stuck): retry restarts the
/// stages, back cancels the rental.
class UnlockingScreen extends StatefulWidget {
  const UnlockingScreen({
    super.key,
    this.timeout = const Duration(seconds: 10),
  });

  final Duration timeout;

  /// Mock pace of the stages.
  static const stageDuration = Duration(milliseconds: 800);

  @override
  State<UnlockingScreen> createState() => _UnlockingScreenState();
}

class _Stage {
  const _Stage(this.title, this.detail, [this.lottie]);

  final String title;
  final String detail;
  final String? lottie;
}

class _UnlockingScreenState extends State<UnlockingScreen> {
  /// Stage the bay is waiting on until [rentalSession] reports released.
  static const _lockStage = 2;

  /// Index of the current stage; earlier ones are done. Equals the stage
  /// count once all are done.
  int _current = 0;
  Timer? _timer;
  Timer? _deadline;
  RentalError? _error;
  late Station _station;
  late int _bay;

  /// The bay didn't open (simulated); stages are on hold.
  bool _stuck = false;

  @override
  void initState() {
    super.initState();
    _station = rentalSession.station ?? Repos.stations.all.first;
    _bay = rentalSession.bayIndex ?? _station.bestBayIndex ?? 0;
    rentalSession.addListener(_onSession);
    if (rentalSession.state == RentalState.idle ||
        rentalSession.state == RentalState.returned ||
        rentalSession.state == RentalState.kept) {
      unawaited(_request());
    } else {
      _startDeadline();
      _schedule();
    }
  }

  void _startDeadline() {
    _deadline?.cancel();
    if (_released) return;
    _deadline = Timer(widget.timeout, () => _fail(const UnlockFailedError()));
  }

  Future<void> _request() async {
    _startDeadline();
    _schedule();
    try {
      await rentalSession.unlock(_station, _bay);
    } on RentalError catch (error) {
      if (mounted && !_stuck) _fail(error);
    }
  }

  void _fail(RentalError error) {
    _timer?.cancel();
    _timer = null;
    _deadline?.cancel();
    if (rentalSession.state == RentalState.unlocking ||
        rentalSession.state == RentalState.released) {
      rentalSession.reset();
    }
    if (mounted) {
      setState(() {
        _stuck = true;
        _error = error;
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _deadline?.cancel();
    rentalSession.removeListener(_onSession);
    super.dispose();
  }

  bool get _released => rentalSession.state == RentalState.released;

  void _onSession() {
    if (_released) _deadline?.cancel();
    if (_released && _timer == null && !_stuck) _schedule();
  }

  /// Advances one stage per [UnlockingScreen.stageDuration], holding on the
  /// lock stage until the bay is released.
  void _schedule() {
    _timer = null;
    if (_current >= _lockStage && !_released) return;
    _timer = Timer(UnlockingScreen.stageDuration, () {
      if (!mounted) return;
      if (_current == _stages.length - 1) {
        Navigator.of(context).pushReplacementNamed(AppRoutes.release);
        return;
      }
      setState(() => _current++);
      _schedule();
    });
  }

  void _simulateStuck() => _fail(const UnlockFailedError());

  void _retry() {
    setState(() {
      _stuck = false;
      _error = null;
      _current = 0;
    });
    unawaited(_request());
  }

  void _back() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      AppRoutes.enterApp(context);
    }
  }

  void _onPop(bool didPop, Object? _) {
    if (didPop &&
        (rentalSession.state == RentalState.unlocking ||
            rentalSession.state == RentalState.released)) {
      rentalSession.reset();
    }
  }

  List<_Stage> get _stages => [
    _Stage(
      tr('الطلب اتبعت', 'Request sent'),
      tr('طلب في المحاكاة المحلية', 'Request in the local simulator'),
      'shield',
    ),
    _Stage(
      tr('بنراجع الخانة', 'Checking the bay'),
      tr('${_station.code} · محاكاة', '${_station.code} · simulation'),
    ),
    _Stage(
      tr('القفل بيفتح', 'Lock opening'),
      tr(
        'مستنيين تأكيد الفتح من المحاكاة',
        'Waiting for the simulated opening confirmation',
      ),
      'unlock',
    ),
    _Stage(
      tr('اسحب الوحدة', 'Pull the unit'),
      tr('أكد الاستلام في الخطوة الجاية', 'Confirm pickup in the next step'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bay = (rentalSession.bayIndex ?? 0) + 1;
    final stages = _stages;
    if (_stuck) {
      return PopScope(
        canPop: true,
        onPopInvokedWithResult: _onPop,
        child: Scaffold(
          backgroundColor: BunoDark.background,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
              child: BunoEmptyState(
                header: Text(tr('الخانة', 'Bay'), style: BunoType.title),
                icon: const BunoLottieIcon(
                  name: 'unlock',
                  size: 40,
                  color: BunoColors.warning,
                  playKey: 0,
                ),
                title: tr('الخانة مفتحتش', "The bay didn't open"),
                body: _error?.message ?? const UnlockFailedError().message,
                actionLabel: tr('جرّب تاني', 'Try again'),
                onAction: _retry,
                linkLabel: tr('رجوع', 'Back'),
                onLink: _back,
              ),
            ),
          ),
        ),
      );
    }
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: BunoDark.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: BunoSize.touchMin,
                  child: Center(
                    child: Text(
                      tr('بنفتح الخانة', 'Opening the bay'),
                      style: BunoType.title,
                    ),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        vertical: BunoSpace.s6,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('خانة', 'Bay'),
                            style: BunoType.bodySm.copyWith(
                              color: BunoDark.text_secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Semantics(
                            label: tr('خانة $bay', 'Bay $bay'),
                            excludeSemantics: true,
                            child: BunoText(
                              '#$bay',
                              style: BunoType.display.copyWith(
                                fontSize: 72,
                                height: 1.15,
                                color: BunoColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: BunoSpace.s5),
                          for (var i = 0; i < stages.length; i++)
                            BunoStepRow(
                              title: stages[i].title,
                              detail: stages[i].detail,
                              lottie: stages[i].lottie,
                              status: i < _current
                                  ? BunoStepStatus.done
                                  : i == _current
                                  ? BunoStepStatus.current
                                  : BunoStepStatus.next,
                              last: i == stages.length - 1,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (kDebugMode)
                  BunoTextLink(
                    tr('تجربة: الخانة علقت', 'Test: bay stuck'),
                    onTap: _simulateStuck,
                    color: BunoColors.info,
                  ),
                Text(
                  tr(
                    'مفيش فلوس بتتخصم غير لما الوحدة تخرج فعلًا.',
                    "Nothing is charged until the unit is actually out.",
                  ),
                  textAlign: TextAlign.center,
                  style: BunoType.caption.copyWith(
                    color: BunoDark.text_secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
