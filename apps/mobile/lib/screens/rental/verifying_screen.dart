import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_step_row.dart';

/// /verifying (reference 40_verifying): four server checks before the bay
/// opens — the code is Buno's, the station is online, the code is still
/// valid, the account and balance. Each takes [checkDuration] in the mock;
/// when all pass it unlocks [bayIndex] at [station] and replaces itself
/// with /unlocking. Back is disabled.
class VerifyingScreen extends StatefulWidget {
  const VerifyingScreen({super.key, required this.station, required this.bayIndex});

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

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    _timer = Timer(VerifyingScreen.checkDuration, () {
      if (!mounted) return;
      if (_current == _checks.length - 1) {
        unawaited(rentalSession.unlock(widget.station, widget.bayIndex));
        Navigator.of(context).pushReplacementNamed(AppRoutes.unlocking);
        return;
      }
      setState(() => _current++);
      _schedule();
    });
  }

  List<(String, String)> get _checks => [
        ('الكود بتاع بونو', 'موقّع من السيرفر، مش منسوخ'),
        ('المحطة متصلة دلوقتي', '${widget.station.code} · آخر نبضة من 3 ث'),
        ('الكود لسه صالح', 'بيتغير كل 30 ثانية'),
        ('حسابك ورصيدك', 'رصيدك يغطي أول ساعة'),
      ];

  @override
  Widget build(BuildContext context) {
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
                  child: Center(child: Text('بنتأكد من الطلب', style: BunoType.title)),
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: BunoSpace.s6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'قبل ما الخانة تفتح',
                            style: BunoType.bodySm.copyWith(
                              color: BunoDark.text_secondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: BunoSpace.s5),
                          for (var i = 0; i < checks.length; i++)
                            BunoStepRow(
                              title: checks[i].$1,
                              detail: i == _current ? 'بنراجع…' : checks[i].$2,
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
                Text(
                  'ده بيحمي من الأكواد المنسوخة والمحطات المزيفة.',
                  textAlign: TextAlign.center,
                  style: BunoType.caption.copyWith(color: BunoDark.text_secondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
