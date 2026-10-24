import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_back_button.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_charge_bar.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_info_row.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_text.dart';

/// Bay colour by charge: green ≥50, amber 20–49, red <20, grey when empty.
Color chargeColor(int? charge) => switch (charge) {
      null => BunoDark.border,
      >= 50 => BunoColors.success,
      >= 20 => BunoColors.warning,
      _ => BunoColors.error,
    };

/// /station (reference 03_station): the station's 8 bays and prices, with a
/// CTA that takes the most-charged unit. Unknown code → "station not found".
class StationScreen extends StatelessWidget {
  const StationScreen({super.key, this.code});

  /// Raw QR text or a typed `BUN-01` code.
  final String? code;

  @override
  Widget build(BuildContext context) {
    final station = stationByCode(code);
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
          child: station == null ? _NotFound(code: code) : _StationBody(station: station),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        BunoLogo(height: 24.4),
        Spacer(),
        BunoBackButton(),
      ],
    );
  }
}

class _StationBody extends StatelessWidget {
  const _StationBody({required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    final best = station.bestBayIndex;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: BunoSpace.s4, bottom: BunoSpace.s4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(station.name, style: BunoType.h1, maxLines: 2),
                const SizedBox(height: BunoSpace.s1),
                BunoText(
                  '${station.readyCount} جاهزين · ${station.emptyCount} خانة فاضية للإرجاع'
                  ' · ${station.walkMinutes} دقايق مشي',
                  maxLines: 2,
                  style: BunoType.bodySm.copyWith(
                    color: BunoDark.text_secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: BunoSpace.s5),
                _BayGrid(bays: station.bays, highlight: best),
                const SizedBox(height: BunoSpace.s5),
                const BunoInfoRow('أول ساعة', '[السعر]', verticalPadding: BunoSpace.s1),
                const BunoInfoRow('بعدها', '[السعر] / دقيقة', verticalPadding: BunoSpace.s1),
              ],
            ),
          ),
        ),
        BunoPrimaryButton(
          label: best == null ? 'مفيش وحدات جاهزة' : 'خد الـ ${station.bays[best]}%',
          icon: BunoIcons.scan,
          onPressed: best == null
              ? null
              : () => Navigator.of(context).pushNamed(
                    AppRoutes.confirm,
                    arguments: (station, best),
                  ),
        ),
      ],
    );
  }
}

/// 2 rows × 4 bays, numbered from the start side.
class _BayGrid extends StatelessWidget {
  const _BayGrid({required this.bays, required this.highlight});

  final List<int?> bays;
  final int? highlight;

  @override
  Widget build(BuildContext context) {
    const perRow = 4;
    final rows = (bays.length / perRow).ceil();
    return Column(
      children: [
        for (var r = 0; r < rows; r++) ...[
          if (r > 0) const SizedBox(height: BunoSpace.s3),
          Row(
            children: [
              for (var c = 0; c < perRow; c++) ...[
                if (c > 0) const SizedBox(width: BunoSpace.s2),
                Expanded(
                  child: r * perRow + c < bays.length
                      ? _Bay(
                          number: r * perRow + c + 1,
                          charge: bays[r * perRow + c],
                          selected: highlight == r * perRow + c,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _Bay extends StatelessWidget {
  const _Bay({required this.number, required this.charge, required this.selected});

  final int number;
  final int? charge;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = charge;
    return Semantics(
      label: c == null ? 'خانة $number فاضية' : 'خانة $number، $c%',
      excludeSemantics: true,
      child: Container(
        height: 104,
        padding: const EdgeInsets.fromLTRB(BunoSpace.s2, BunoSpace.s3, BunoSpace.s2, BunoSpace.s3),
        decoration: BoxDecoration(
          color: BunoDark.card,
          borderRadius: BorderRadius.circular(BunoRadius.lg),
          border: Border.all(
            color: selected ? BunoColors.primary : BunoDark.border,
            width: selected ? BunoStroke.defaultWidth : BunoStroke.hairline,
          ),
        ),
        child: Column(
          children: [
            FittedBox(
              child: BunoText(
                c == null ? 'فاضية' : '$c%',
                style: BunoType.bodySm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: c == null ? BunoDark.text_disabled : BunoDark.text_primary,
                ),
              ),
            ),
            const Spacer(),
            BunoText(
              '$number',
              style: BunoType.caption.copyWith(color: BunoDark.text_secondary),
            ),
            const SizedBox(height: BunoSpace.s1),
            LayoutBuilder(
              builder: (context, box) => BunoChargeBar(
                width: box.maxWidth,
                value: c == null ? 1 : c / 100,
                color: chargeColor(c),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.code});

  final String? code;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Header(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: BunoSpace.s7),
            child: Column(
              children: [
                const BunoIcon(BunoIcons.warning, color: BunoColors.warning, size: BunoSize.iconLg),
                const SizedBox(height: BunoSpace.s4),
                Text('مش لاقيين المحطة دي', style: BunoType.h2, textAlign: TextAlign.center),
                const SizedBox(height: BunoSpace.s2),
                if (code != null && code!.isNotEmpty)
                  BunoText(
                    code!,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: BunoType.title.copyWith(color: BunoDark.text_secondary),
                  ),
                const SizedBox(height: BunoSpace.s2),
                Text(
                  'اتأكد من الكود المكتوب على المحطة وامسح تاني. مفيش أي فلوس اتخصمت.',
                  textAlign: TextAlign.center,
                  style: BunoType.body.copyWith(color: BunoDark.text_secondary),
                ),
              ],
            ),
          ),
        ),
        BunoPrimaryButton(
          label: 'امسح تاني',
          icon: BunoIcons.scan,
          onPressed: () => Navigator.of(context)
              .pushNamedAndRemoveUntil(AppRoutes.scan, (r) => r.isFirst),
        ),
      ],
    );
  }
}
