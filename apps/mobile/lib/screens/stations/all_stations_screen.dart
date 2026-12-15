import 'package:flutter/material.dart';

import '../../app_routes.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_search.dart';
import '../../data/mock_station_info.dart';
import '../../data/repositories.dart';
import '../../data/user_location.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_heart.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../home/home_card.dart' show HomeCalm;
import '../home/home_state_bodies.dart' show ClosedPill;

/// /stations/all (reference 108), from home's list button: every station
/// nearest first with its walk and ready units (free slots, in blue,
/// while renting); closed ones dimmed with a red pill. A row goes back to
/// home with that station selected; "?" opens /how-it-works.
class AllStationsScreen extends StatelessWidget {
  const AllStationsScreen({super.key});

  static const _gutter = 20.0;

  List<Station> get _sorted => [...Repos.stations.all]
    ..sort((a, b) => (a.metersAway ?? double.infinity).compareTo(b.metersAway ?? double.infinity));

  void _backToMap(BuildContext context, [Station? picked]) {
    final nav = Navigator.of(context);
    if (nav.canPop()) {
      nav.pop(picked);
    } else {
      nav.pushReplacementNamed(AppRoutes.home, arguments: picked?.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([UserLocation.shared, Repos.favorites, rentalSession]),
          builder: (context, _) => _body(context),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final renting = rentalSession.state == RentalState.active;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(_gutter, 18, _gutter, BunoSpace.s3),
          child: Row(
            children: [
              Expanded(child: BunoText(tr('كل المحطات', 'All stations'), maxLines: 1, style: BunoType.h1)),
              const SizedBox(width: BunoSpace.s3),
              BunoPressable(
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.howItWorks),
                semanticLabel: tr('إزاي بونو بيشتغل', 'How Buno works'),
                child: Container(
                  width: BunoSize.touchMin,
                  height: BunoSize.touchMin,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: BunoDark.surface,
                    border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
                  ),
                  child: const BunoIcon(BunoIcons.help, size: BunoSize.iconSm, color: BunoDark.text_primary),
                ),
              ),
              const SizedBox(width: BunoSpace.s2),
              BunoPressable(
                onTap: () => _backToMap(context),
                semanticLabel: tr('الخريطة', 'Map'),
                child: Container(
                  height: BunoSize.touchMin,
                  padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
                  decoration: BoxDecoration(
                    color: BunoDark.surface,
                    borderRadius: BorderRadius.circular(BunoRadius.pill),
                    border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const BunoIcon(BunoIcons.location, size: BunoSize.iconSm, color: BunoColors.primary),
                      const SizedBox(width: BunoSpace.s2),
                      BunoText(tr('الخريطة', 'Map'), style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _gutter),
          child: BunoText(tr('مترتبة حسب الأقرب ليك', 'Sorted by distance from you'), style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary)),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(_gutter, BunoSpace.s2, _gutter, BunoSpace.s6),
            children: [
              for (final s in _sorted)
                _Row(
                  station: s,
                  renting: renting,
                  favorite: Repos.favorites.contains(s),
                  onTap: () => _backToMap(context, s),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.station, required this.renting, required this.favorite, required this.onTap});

  final Station station;

  /// Free slots (blue) instead of ready units (green).
  final bool renting;
  final bool favorite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final open = isStationOpen(station);
    final meters = station.metersAway;
    final walk = tr('${station.walkMinutes} د مشي', '${station.walkMinutes} min walk');
    final count = renting ? station.emptyCount : station.readyCount;
    final countLabel = renting ? tr('فاضيين', 'free') : tr('جاهزين', 'ready');
    final countColor = count == 0 ? BunoDark.text_secondary : renting ? HomeCalm.returnBlue : BunoColors.primary;
    return BunoPressable(
      onTap: onTap,
      semanticLabel: [
        station.name,
        if (!open) tr('مقفولة دلوقتي', 'closed now'),
        renting ? tr('${station.emptyCount} فاضي', '${station.emptyCount} free') : tr('${station.readyCount} جاهز', '${station.readyCount} ready'),
        walk,
      ].join(tr('، ', ', ')),
      child: Opacity(
        opacity: open ? 1 : 0.6,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(vertical: BunoSpace.s3),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: HomeCalm.cardLine))),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: BunoText(station.name, maxLines: 1, style: BunoType.title.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        if (favorite) ...[
                          const SizedBox(width: BunoSpace.s1),
                          const BunoHeart(on: true, size: 16),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    BunoText(
                      meters == null ? walk : '$walk · ${distanceLabel(meters)}',
                      maxLines: 1,
                      style: BunoType.bodySm.copyWith(color: BunoDark.text_secondary),
                    ),
                    if (!open) ...[
                      const SizedBox(height: BunoSpace.s1),
                      const ClosedPill(),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: BunoSpace.s3),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  BunoText('$count', style: BunoType.h2.copyWith(fontWeight: FontWeight.w700, color: countColor)),
                  BunoText(countLabel, style: BunoType.caption.copyWith(color: BunoDark.text_secondary)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
