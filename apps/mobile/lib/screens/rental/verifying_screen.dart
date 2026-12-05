import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../data/repositories.dart';
import '../../widgets/buno_empty_state.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../wallet/insufficient_balance_sheet.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_step_row.dart';
import '../../l10n/buno_locale.dart';

/// Evaluates local fixture eligibility before requesting a mock unlock.
/// Errors stay on this screen and allow returning without a charge.
class VerifyingScreen extends StatefulWidget {
  const VerifyingScreen({
    super.key,
    required this.station,
    required this.bayIndex,
  });

  final Station station;
  final int bayIndex;

  /// Mock time per check.
  static const checkDuration = Duration(milliseconds: 500);

  @override
  State<VerifyingScreen> createState() => _VerifyingScreenState();
}

class _VerifyingScreenState extends State<VerifyingScreen> {
  /// Index of the check in progress; equals the count once all passed.
  int _current = 0;
  Timer? _timer;
  RentalError? _error;
  bool _unlocking = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_unlocking && rentalSession.state == RentalState.unlocking) {
      rentalSession.reset();
    }
    super.dispose();
  }

  void _schedule() {
    _timer = Timer(VerifyingScreen.checkDuration, () async {
      if (!mounted) return;
      try {
        switch (_current) {
          case 0:
            if (!Repos.stations.all.any((s) => identical(s, widget.station))) {
              throw const UnknownStationError();
            }
          case 1:
            rentalSession.validateStation(widget.station);
          case 2:
            rentalSession.validateBay(widget.station, widget.bayIndex);
          case 3:
            rentalSession.validateBalance();
        }
        setState(() => _current++);
        if (_current < _checks.length) {
          _schedule();
          return;
        }
        _unlocking = true;
        await rentalSession
            .unlock(widget.station, widget.bayIndex)
            .timeout(const Duration(seconds: 10));
        _unlocking = false;
        if (!mounted) return;
        if (rentalSession.state != RentalState.unlocking &&
            rentalSession.state != RentalState.released) {
          throw const UnlockFailedError();
        }
        Navigator.of(context).pushReplacementNamed(AppRoutes.unlocking);
      } on RentalError catch (error) {
        _unlocking = false;
        if (mounted) setState(() => _error = error);
      } on TimeoutException {
        _unlocking = false;
        if (rentalSession.state == RentalState.unlocking) rentalSession.reset();
        if (mounted) setState(() => _error = const UnlockFailedError());
      }
    });
  }

  void _back() {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop();
    } else {
      AppRoutes.enterApp(context);
    }
  }

  List<(String, String)> get _checks => [
    (
      tr('المحطة معروفة لبونو', 'Buno recognizes this station'),
      tr('الكود يطابق محطة مسجلة', 'The code matches a registered station'),
    ),
    (
      tr('المحطة شغالة دلوقتي', 'Station is open now'),
      tr('مواعيد العمل وحالة الصيانة', 'Opening hours and maintenance status'),
    ),
    (
      tr('فيه وحدة جاهزة في الخانة', 'A unit is ready in the bay'),
      tr('شحن الوحدة كافي للإيجار', 'The unit has enough charge to rent'),
    ),
    (
      tr('رصيدك يكفي', 'Your balance is sufficient'),
      tr('الرصيد يغطي الحد الأدنى', 'Balance meets the minimum'),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) {
      final lowBalance = error is InsufficientBalanceError;
      return Scaffold(
        backgroundColor: BunoDark.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: BunoEmptyState(
              icon: const BunoLottieIcon(
                name: 'warning',
                size: 40,
                color: BunoColors.warning,
                playKey: 0,
              ),
              title: error.message,
              body: lowBalance
                  ? tr(
                      'اشحن محفظتك عشان تقدر تكمّل الإيجار.',
                      'Top up your wallet to continue renting.',
                    )
                  : tr(
                      'راجع المحطة والخانة وجرّب تاني. مفيش فلوس اتخصمت.',
                      'Check the station and bay, then try again. Nothing was charged.',
                    ),
              actionLabel: lowBalance
                  ? tr('اشحن دلوقتي', 'Top up now')
                  : tr('رجوع', 'Back'),
              onAction: lowBalance ? () => showLowBalanceSheet(context) : _back,
              linkLabel: lowBalance ? tr('رجوع', 'Back') : null,
              onLink: lowBalance ? _back : null,
            ),
          ),
        ),
      );
    }
    final checks = _checks;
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
                      tr('بنتأكد من الطلب', 'Checking the request'),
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
                            tr('قبل ما الخانة تفتح', 'before the bay opens'),
                            style: BunoType.bodySm.copyWith(
                              color: BunoDark.text_secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: BunoSpace.s5),
                          for (var i = 0; i < checks.length; i++)
                            BunoStepRow(
                              title: checks[i].$1,
                              detail: i == _current
                                  ? tr('بنراجع…', 'Checking…')
                                  : checks[i].$2,
                              lottie: 'shield',
                              status: i < _current
                                  ? BunoStepStatus.done
                                  : i == _current
                                  ? BunoStepStatus.current
                                  : BunoStepStatus.next,
                              last: i == checks.length - 1,
                            ),
                        ],
                      ),
                    ),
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
