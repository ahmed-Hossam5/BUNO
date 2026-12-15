import 'package:flutter/material.dart';

import '../../data/mock_rental.dart';
import '../../data/mock_search.dart';
import '../../data/mock_station_info.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_buttons.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';

/// "التحرير" from "محطة التحرير", "Tahrir" from "Tahrir Station".
String shortStationName(String name) => name.replaceFirst('محطة ', '').replaceFirst(' Station', '');

TextStyle get _secondary => BunoType.bodySm.copyWith(color: BunoDark.text_secondary);

/// A bay is held (reference 112): the station, "محجوزلك لمدة 9:45" in amber
/// (opens /reserved), "امسح وخد بونو" and cancel. Runs out on its own.
class HomeReservedBody extends StatelessWidget {
  const HomeReservedBody({
    super.key,
    required this.reservation,
    required this.remaining,
    required this.onScan,
    required this.onCancel,
    required this.onCountdown,
  });

  final Reservation reservation;
  final Duration remaining;
  final VoidCallback onScan;
  final VoidCallback onCancel;

  /// Opens /reserved.
  final VoidCallback onCountdown;

  @override
  Widget build(BuildContext context) {
    final station = reservation.station;
    final charge = station.bays[reservation.bayIndex];
    final m = remaining.inMinutes, s = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BunoText(station.name, maxLines: 1, style: BunoType.h2.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: BunoSpace.s1),
        BunoText(
          [
            tr('${station.walkMinutes} د مشي', '${station.walkMinutes} min walk'),
            tr('خانة #${reservation.bayIndex + 1}', 'Bay #${reservation.bayIndex + 1}'),
            if (charge != null) '$charge%',
          ].join(' · '),
          maxLines: 1,
          style: _secondary,
        ),
        const SizedBox(height: BunoSpace.s3),
        BunoPressable(
          onTap: onCountdown,
          semanticLabel: tr('فاضل على الحجز $m دقيقة', 'Hold ends in $m minutes'),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: BunoText(
              tr('محجوزلك لمدة $m:$s', 'Held for you for $m:$s'),
              maxLines: 1,
              style: BunoType.title.copyWith(fontWeight: FontWeight.w700, color: BunoColors.warning),
            ),
          ),
        ),
        const SizedBox(height: BunoSpace.s4),
        BunoPrimaryButton(label: tr('امسح وخد بونو', 'Scan & take Buno'), icon: BunoIcons.scan, radius: 28, onPressed: onScan),
        BunoTextLink(tr('إلغاء الحجز', 'Cancel reservation'), onTap: onCancel),
      ],
    );
  }
}

/// "مقفولة دلوقتي" in red.
class ClosedPill extends StatelessWidget {
  const ClosedPill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s3, vertical: BunoSpace.s1),
      decoration: BoxDecoration(
        color: BunoColors.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(BunoRadius.pill),
      ),
      child: BunoText(
        tr('مقفولة دلوقتي', 'Closed now'),
        maxLines: 1,
        style: BunoType.caption.copyWith(fontWeight: FontWeight.w600, color: BunoColors.error),
      ),
    );
  }
}

/// A closed station picked on the map (reference 113): why and when it
/// opens, the nearest open station, and a button that selects it.
class HomeClosedBody extends StatelessWidget {
  const HomeClosedBody({super.key, required this.station, required this.open, required this.onTakeMe});

  final Station station;

  /// Nearest open station with a ready unit; null when none is open.
  final Station? open;
  final ValueChanged<Station> onTakeMe;

  @override
  Widget build(BuildContext context) {
    final other = open;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: BunoText(station.name, maxLines: 1, style: BunoType.h2.copyWith(fontWeight: FontWeight.w700))),
            const SizedBox(width: BunoSpace.s2),
            const ClosedPill(),
          ],
        ),
        const SizedBox(height: BunoSpace.s2),
        BunoText(stationInfo(station).closedLabel(stationClock()), maxLines: 2, style: _secondary),
        if (other != null) ...[
          const SizedBox(height: BunoSpace.s4),
          Row(
            children: [
              Expanded(
                child: BunoText(
                  tr('${other.name} · ${other.walkMinutes} د مشي', '${other.name} · ${other.walkMinutes} min walk'),
                  maxLines: 1,
                  style: BunoType.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: BunoSpace.s2),
              Semantics(
                label: tr('${other.readyCount} جاهزين', '${other.readyCount} ready'),
                excludeSemantics: true,
                child: BunoText(tr('${other.readyCount} جاهزين', '${other.readyCount} ready'),
                    style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w700, color: BunoColors.primary)),
              ),
            ],
          ),
          const SizedBox(height: BunoSpace.s4),
          BunoPrimaryButton(
            label: tr('أقرب محطة شغالة', 'Nearest open station'),
            icon: BunoIcons.location,
            onPressed: () => onTakeMe(other),
          ),
        ],
      ],
    );
  }
}

/// Location refused or off (reference 110): turn it on (asks, or opens the
/// phone's settings), or pick a station from the list.
class HomeLocationOffBody extends StatelessWidget {
  const HomeLocationOffBody({super.key, required this.onEnable, required this.onList});

  final VoidCallback onEnable;
  final VoidCallback onList;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: BunoDark.elevated),
              child: const BunoIcon(BunoIcons.location, color: BunoDark.text_secondary),
            ),
            const SizedBox(width: BunoSpace.s3),
            Expanded(
              child: BunoText(
                tr('فعّل اللوكيشن عشان نلاقيلك أقرب محطة', 'Turn on location so we can find your nearest station'),
                maxLines: 2,
                style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: BunoSpace.s4),
        BunoPrimaryButton(label: tr('فعّل اللوكيشن', 'Turn on location'), icon: BunoIcons.location, onPressed: onEnable),
        BunoTextLink(tr('اختار محطة من الليستة', 'Pick a station from the list'), onTap: onList),
      ],
    );
  }
}

/// The nearest station is over [HomeNothingNearBody.farMeters] away
/// (reference 111): which one and how far, directions, and "بلّغني".
class HomeNothingNearBody extends StatelessWidget {
  const HomeNothingNearBody({
    super.key,
    required this.station,
    required this.meters,
    required this.notifyOn,
    required this.onDirections,
    required this.onNotify,
  });

  /// Beyond this, home says there is no station nearby.
  static const farMeters = 2000.0;

  final Station station;
  final double meters;
  final bool notifyOn;
  final VoidCallback onDirections;
  final VoidCallback onNotify;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BunoText(tr('مفيش محطة قريبة منك', 'No station near you'), style: BunoType.h3.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: BunoSpace.s1),
        BunoText(
          tr('أقرب محطة: ${shortStationName(station.name)} · ${distanceLabel(meters)}',
              'Nearest: ${shortStationName(station.name)} · ${distanceLabel(meters)}'),
          maxLines: 2,
          style: _secondary,
        ),
        const SizedBox(height: BunoSpace.s4),
        BunoPrimaryButton(label: tr('وريني الاتجاهات', 'Show me directions'), icon: BunoIcons.location, onPressed: onDirections),
        BunoTextLink(
          notifyOn ? tr('هنبلّغك أول ما محطة تفتح قريب', "We'll tell you when one opens nearby") : tr('بلّغني لما محطة تفتح قريب', 'Tell me when one opens nearby'),
          color: notifyOn ? BunoColors.primary : BunoDark.text_secondary,
          onTap: onNotify,
        ),
      ],
    );
  }
}
