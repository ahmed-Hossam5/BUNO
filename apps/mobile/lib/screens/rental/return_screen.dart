import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/repositories.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_demo_chip.dart';
import '../../widgets/buno_empty_state.dart';
import '../../widgets/buno_lottie_icon.dart';
import '../../widgets/buno_text_link.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_title_bar.dart';
import '../../l10n/buno_locale.dart';

/// /return (reference 10_return_how): how to put the unit back, with the
/// station's data-driven bays and one empty bay lit. A debug-only link simulates the
/// return into the nearest station and opens /return/done; another shows
/// the station-full state (reference 30_state_station_full).
class ReturnScreen extends StatefulWidget {
  const ReturnScreen({super.key, this.station});

  final Station? station;

  static const _cellWidth = 52.0;
  static const _cellHeight = 84.0;
  static const _gap = BunoSpace.s2;

  /// The bay lit in the diagram: the nearest station's first empty bay.
  static int get litBay => Repos.stations.nearestReturn()?.firstEmptyBay ?? 0;

  @override
  State<ReturnScreen> createState() => _ReturnScreenState();
}

class _ReturnScreenState extends State<ReturnScreen> {
  static const _gap = ReturnScreen._gap;
  bool _waitingForReturn = false;

  /// The station has no empty bay (simulated).
  bool _full = false;

  void _openNearest() => Navigator.of(context).pushNamed(
    AppRoutes.stations,
    arguments: Repos.stations.nearestReturn()?.code,
  );

  void _toast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _simulateReturn() async {
    final station = Repos.stations.nearestReturn();
    if (rentalSession.state != RentalState.active || station == null) {
      _toast(tr('مفيش إيجار شغّال', 'No active rental'));
      return;
    }
    if (_waitingForReturn) return;
    setState(() => _waitingForReturn = true);
    try {
      await rentalSession.requestReturn(station, station.firstEmptyBay!);
    } catch (_) {
      if (mounted) {
        setState(() => _waitingForReturn = false);
        _toast(
          tr(
            'الإرجاع متأكدش. جرّب تاني.',
            'Return was not confirmed. Try again.',
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.returnDone,
      ModalRoute.withName(AppRoutes.home),
    );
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
              header: BunoTitleBar(tr('الإرجاع', 'Return')),
              icon: const BunoLottieIcon(
                name: 'warning',
                size: 40,
                color: BunoColors.warning,
                playKey: 0,
              ),
              title: tr('المحطة مليانة', 'Station is full'),
              body: tr(
                'مفيش خانة فاضية هنا. اختار أقرب محطة فيها مكان للإرجاع.',
                'No free bay here. Choose the nearest station with space to return it.',
              ),
              actionLabel: tr(
                'ودّيني لأقرب محطة فيها مكان',
                'Take me to the nearest station with space',
              ),
              onAction: _openNearest,
            ),
          ),
        ),
      );
    }
    final station = widget.station ?? Repos.stations.nearestReturn();
    final lit = station?.firstEmptyBay;
    final count = station?.bays.length ?? 0;
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BunoTitleBar(tr('ترجّعه إزاي', 'How to return it')),
              if (_waitingForReturn)
                Text(
                  tr(
                    'مستنيين المحطة تتعرف عليه…',
                    'Waiting for the station to recognize it…',
                  ),
                  textAlign: TextAlign.center,
                  style: BunoType.bodySm,
                ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: BunoSpace.s4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          label: lit == null
                              ? tr('مفيش خانة فاضية', 'No free bay')
                              : tr(
                                  'الخانة المنوّرة رقم ${lit + 1}',
                                  'Lit bay number ${lit + 1}',
                                ),
                          excludeSemantics: true,
                          child: Column(
                            children: [
                              for (
                                var row = 0;
                                row < (count / 2).ceil();
                                row++
                              ) ...[
                                if (row > 0) const SizedBox(height: _gap),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  textDirection: TextDirection.ltr,
                                  children: [
                                    for (var col = 0; col < 2; col++) ...[
                                      if (col > 0) const SizedBox(width: _gap),
                                      if (row * 2 + col < count)
                                        _BayCell(
                                          key: ValueKey(
                                            'return-bay-${row * 2 + col + 1}',
                                          ),
                                          number: row * 2 + col + 1,
                                          lit: row * 2 + col == lit,
                                        )
                                      else
                                        const SizedBox(
                                          width: ReturnScreen._cellWidth,
                                        ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: BunoSpace.s6),
                        Text(
                          tr('حطه في الخانة المنوّرة', 'Put it in the lit bay'),
                          textAlign: TextAlign.center,
                          style: BunoType.h2,
                        ),
                        const SizedBox(height: BunoSpace.s2),
                        Text(
                          tr(
                            'أي محطة بونو. الكابل يدخل الأول، والخانة هتتقفل لوحدها.',
                            'Any Buno station. Cable goes in first, and the bay locks by itself.',
                          ),
                          textAlign: TextAlign.center,
                          style: BunoType.bodySm.copyWith(
                            color: BunoDark.text_secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        BunoDemoOnly(
                          child: Padding(
                            padding: const EdgeInsets.only(top: BunoSpace.s3),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: BunoSpace.s2,
                              runSpacing: BunoSpace.s2,
                              children: [
                                BunoDemoChip(
                                  label: tr('حطيته في الخانة', 'I put it in the bay'),
                                  onTap: () { if (!_waitingForReturn) _simulateReturn(); },
                                ),
                                BunoDemoChip(
                                  label: tr('المحطة مليانة', 'Station full'),
                                  onTap: () => setState(() => _full = true),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              BunoPrimaryButton(
                label: tr(
                  'ودّيني لأقرب محطة',
                  'Take me to the nearest station',
                ),
                leading: const BunoLottieIcon(
                  name: 'navigate',
                  color: BunoDark.on_primary,
                ),
                onPressed: _openNearest,
              ),
              const SizedBox(height: BunoSpace.s2),
              BunoTextLink(
                tr('المحطة مش بتستلم؟', "Station won't take it?"),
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
  const _BayCell({super.key, required this.lit, required this.number});

  final int number;

  final bool lit;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: ReturnScreen._cellWidth,
      height: ReturnScreen._cellHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: lit ? BunoColors.primary_soft : BunoDark.card,
        borderRadius: BorderRadius.circular(BunoRadius.md),
        border: lit
            ? Border.all(
                color: BunoColors.primary,
                width: BunoStroke.defaultWidth,
              )
            : null,
        boxShadow: lit ? const [BunoElevation.glow] : null,
      ),
      child: BunoText('$number', style: BunoType.title),
    );
  }
}
