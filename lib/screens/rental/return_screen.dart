import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_empty_state.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text_link.dart';
import '../../widgets/buno_title_bar.dart';

/// /return (reference 10_return_how): how to put the unit back, with the
/// station's 2×4 bays and one empty bay lit. A debug-only link simulates the
/// return into the nearest station and opens /return/done; another shows
/// the station-full state (reference 30_state_station_full).
class ReturnScreen extends StatefulWidget {
  const ReturnScreen({super.key});

  static const _cellWidth = 52.0;
  static const _cellHeight = 84.0;
  static const _gap = BunoSpace.s2;

  /// The bay lit in the diagram: the nearest station's first empty bay.
  static int get litBay => nearestReturnStation()?.firstEmptyBay ?? 0;

  @override
  State<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends State<ReturnScreen> {
  static const _gap = ReturnScreen._gap;

  /// The station has no empty bay (simulated).
  bool _full = false;

  void _openNearest() => Navigator.of(context).pushNamed(
        AppRoutes.stations,
        arguments: nearestReturnStation()?.code,
      );

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ));
  }

  void _simulateReturn() {
    final station = nearestReturnStation();
    if (rentalSession.state != RentalState.active || station == null) {
      _toast('مفيش إيجار شغّال');
      return;
    }
    rentalSession.returnTo(station, station.firstEmptyBay!);
    rentalSession.finish(cost: 0);
    Navigator.of(context).pushNamedAndRemoveUntil(AppRoutes.returnDone, ModalRoute.withName(AppRoutes.home));
  }

  @override
  Widget build(BuildContext context) {
    if (_full) {
      return Scaffold(
        backgroundColor: BunoDark.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: BunoEmptyState(
              header: const BunoTitleBar('الإرجاع'),
              icon: const BunoLottieIcon(name: 'warning', size: 40, color: BunoColors.warning, playKey: 0),
              title: 'المحطة مليانة',
              body: 'مفيش خانة فاضية هنا. وقّفنا العدّاد [المدة] لحد ما توصل لمحطة تانية، '
                  'فمش هتدفع عن وقت المشي.',
              actionLabel: 'ودّيني لأقرب محطة فيها مكان',
              onAction: _openNearest,
            ),
          ),
        ),
      );
    }
    final lit = ReturnScreen.litBay;
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const BunoTitleBar('ترجّعه إزاي'),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          label: 'الخانة المنوّرة رقم ${lit + 1}',
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              for (var row = 0; row < 2; row++) ...[
                                if (row > 0) const SizedBox(height: _gap),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (var col = 0; col < 4; col++) ...[
                                      if (col > 0) const SizedBox(width: _gap),
                                      _BayCell(lit: row * 4 + col == lit),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: BunoSpace.s6),
                        Text('حطه في الخانة المنوّرة', textAlign: TextAlign.center, style: BunoType.h2),
                        const SizedBox(height: BunoSpace.s2),
                        Text(
                          'أي محطة بونو. الكابل يدخل الأول، والخانة هتتقفل لوحدها.',
                          textAlign: TextAlign.center,
                          style: BunoType.bodySm.copyWith(
                            color: BunoDark.text_secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (kDebugMode) ...[
                          const SizedBox(height: BunoSpace.s3),
                          BunoTextLink(
                            'تجربة: حطيته في الخانة',
                            onTap: _simulateReturn,
                            color: BunoColors.info,
                          ),
                          BunoTextLink(
                            'تجربة: المحطة مليانة',
                            onTap: () => setState(() => _full = true),
                            color: BunoColors.info,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              BunoPrimaryButton(
                label: 'ودّيني لأقرب محطة',
                leading: const BunoLottieIcon(name: 'navigate', color: BunoDark.on_primary),
                onPressed: _openNearest,
              ),
              const SizedBox(height: BunoSpace.s2),
              BunoTextLink(
                'المحطة مش بتستلم؟',
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.report),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BayCell extends StatelessWidget {
  const _BayCell({required this.lit});

  final bool lit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ReturnScreen._cellWidth,
      height: ReturnScreen._cellHeight,
      decoration: BoxDecoration(
        color: lit ? BunoColors.primary_soft : BunoDark.card,
        borderRadius: BorderRadius.circular(BunoRadius.md),
        border: lit ? Border.all(color: BunoColors.primary, width: BunoStroke.defaultWidth) : null,
        boxShadow: lit ? const [BunoElevation.glow] : null,
      ),
    );
  }
}
