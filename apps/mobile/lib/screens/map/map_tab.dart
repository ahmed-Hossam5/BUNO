import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../app_routes.dart';
import '../../data/home_debug.dart';
import '../../data/mock_map_places.dart';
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
import '../home/home_card.dart';
import '../home/home_map.dart';
import '../home/home_state_bodies.dart';
import '../home/station_parts.dart';
import '../wallet/insufficient_balance_sheet.dart' show blockedByBalance;

/// Filter chips on الخريطة; one at a time.
enum MapFilter {
  hasUnits(Tr('فيها باور بانك', 'Has a power bank')),
  hasReturn(Tr('مكان للإرجاع', 'Return space')),
  openNow(Tr('مفتوحة دلوقتي', 'Open now')),
  favorites(Tr('المفضلة', 'Favourites'));

  const MapFilter(this._label);

  final Tr _label;
  String get label => _label.text;

  bool matches(Station s) => switch (this) {
        hasUnits => s.readyCount > 0,
        hasReturn => s.emptyCount > 0,
        openNow => isStationOpen(s),
        favorites => Repos.favorites.contains(s),
      };
}

/// الخريطة (B2_Map): the full-screen calm map with the stations and the
/// user, search and the list button on top over a black fade, filter
/// chips, and at the bottom swipeable station cards (swiping selects the
/// station and moves the camera; tapping a marker scrolls to its card).
///
/// Instead of the cards, one card shows (first match wins): a held bay
/// (112), a closed station picked on the map (113), location off (110),
/// and no station within 2 km (111). While renting, markers and cards
/// count free return slots in blue.
class MapTab extends StatefulWidget {
  const MapTab({super.key, this.selectCode, this.selectRequest = 0});

  /// Station to select, by code.
  final String? selectCode;

  /// Bumped by the shell each time it asks for [selectCode] again.
  final int selectRequest;

  /// "بلّغني" when no station is nearby (reference 111). Memory only.
  static final nearbyAlert = ValueNotifier<bool>(false);

  /// Card width; the next card peeks beside it.
  static const cardWidth = 318.0;

  /// Height of the swipeable cards.
  static const cardHeight = 172.0;

  @override
  State<MapTab> createState() => MapTabState();
}

class MapTabState extends State<MapTab> {
  static const _side = 20.0;

  final _map = GlobalKey<HomeMapState>();

  /// Ticks the held bay's countdown every second.
  Timer? _ticker;

  /// Tapped on the map, swiped to, or picked in search; null = the default.
  late Station? _selected = stationByCode(widget.selectCode);

  /// The camera keeps this under the anchor instead of the user (a place
  /// picked in search, a swiped-to station).
  LatLng? _focus;

  MapFilter? _filter = MapFilter.hasUnits;

  /// Height of everything at the bottom (recenter + cards), measured.
  double? _bottomHeight;

  PageController? _pager;
  double? _pagerFraction;
  int _pagerIndex = 0;

  /// The pager is moving because the selection changed elsewhere.
  bool _syncing = false;

  bool get _renting => HomeDebug.isRenting;

  @override
  void initState() {
    super.initState();
    rentalSession.addListener(_onChange);
    reservationSession.addListener(_onChange);
    HomeDebug.renting.addListener(_onChange);
    _syncTicker();
  }

  @override
  void didUpdateWidget(MapTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    if (old.selectRequest != widget.selectRequest || old.selectCode != widget.selectCode) {
      final s = stationByCode(widget.selectCode);
      if (s != null) select(s);
    }
  }

  @override
  void dispose() {
    rentalSession.removeListener(_onChange);
    reservationSession.removeListener(_onChange);
    HomeDebug.renting.removeListener(_onChange);
    _ticker?.cancel();
    _pager?.dispose();
    super.dispose();
  }

  /// Selects [station] and moves the camera to it.
  void select(Station station) {
    setState(() {
      _selected = station;
      _focus = placeOf(station);
      if (_filter != null && !_filter!.matches(station)) _filter = null;
    });
  }

  void _onChange() {
    if (!mounted) return;
    // Other screens change the rental while building (e.g. /release starts
    // the unlock); rebuild after that frame.
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _onChange());
      return;
    }
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    final held = !_renting && reservationSession.current != null;
    if (held) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        // A held bay running out notifies, which re-syncs this ticker.
        if (reservationSession.current != null && reservationSession.expireIfDue()) return;
        setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _onBottomHeight(double h) {
    if (!mounted || (_bottomHeight != null && (_bottomHeight! - h).abs() < 0.5)) return;
    setState(() => _bottomHeight = h);
  }

  void _push(String route, [Object? arguments]) => Navigator.of(context).pushNamed(route, arguments: arguments);

  void _onScan() {
    if (blockedByBalance(context)) return;
    _push(AppRoutes.scan);
  }

  /// A tap on another marker selects it; a tap on the selected (open) one
  /// opens its station page.
  void _onStation(Station s, Station current) {
    if (s.id == current.id && isStationOpen(s) && !_renting) {
      _push(AppRoutes.station, s.code);
    } else {
      setState(() {
        _selected = s;
        _focus = null;
      });
    }
  }

  Future<void> _openSearch() => _pickFrom(AppRoutes.search);

  Future<void> _openList() => _pickFrom(AppRoutes.allStations);

  /// A station picked in search or the list is selected; a place (search)
  /// centres the map.
  Future<void> _pickFrom(String route) async {
    final picked = await Navigator.of(context).pushNamed<Object?>(route);
    if (!mounted) return;
    if (picked is Station) {
      select(picked);
    } else if (picked is MapPlace) {
      setState(() {
        _focus = picked.position;
        _selected = null;
      });
    }
  }

  void _recenter() {
    setState(() {
      _selected = null;
      _focus = null;
    });
    _map.currentState?.recenter();
  }

  /// The station on the stations map, with the walk to it.
  void _directions(Station s) => _push(AppRoutes.stations, s.code);

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 2)));
  }

  void _cancelReservation() {
    reservationSession.cancel();
    _toast(tr('اتلغى الحجز', 'Reservation cancelled'));
  }

  void _notifyNearby() {
    MapTab.nearbyAlert.value = true;
    _toast(tr('تمام، هنبلّغك أول ما محطة تفتح قريب منك', "Done. We'll tell you when a station opens near you"));
  }

  Future<void> _toggleFavorite(Station s) async {
    final on = await Repos.favorites.toggle(s);
    if (!mounted) return;
    _toast(on ? tr('اتضافت للمفضلة', 'Added to favourites') : tr('اتشالت من المفضلة', 'Removed from favourites'));
  }

  static double _distance(Station s) => s.metersAway ?? s.walkMinutes * walkMetersPerMinute;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HomeCalm.ground,
      body: LayoutBuilder(
        builder: (context, c) => ListenableBuilder(
          listenable: Listenable.merge([reservationSession, UserLocation.shared, MapTab.nearbyAlert, Repos.favorites]),
          builder: (context, _) => _body(context, c.biggest),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Size size) {
    final renting = _renting;
    final all = Repos.stations.all;
    final location = UserLocation.shared;
    final locationOff = location.needsEnabling;
    final reservation = renting ? null : reservationSession.current;
    final selected = _selected;

    // No station within 2 km of a known location (reference 111).
    Station? closest;
    for (final s in all) {
      final m = s.metersAway;
      if (m != null && (closest == null || m < closest.metersAway!)) closest = s;
    }
    final closestMeters = closest?.metersAway;
    final far = !renting && !locationOff && closestMeters != null && closestMeters > HomeNothingNearBody.farMeters;

    final filter = _filter;
    final shown = [
      for (final s in all)
        if (filter == null || filter.matches(s) || s.id == selected?.id || s.id == reservation?.station.id) s,
    ];
    final cards = [for (final s in shown) if (isStationOpen(s)) s]..sort((a, b) => _distance(a).compareTo(_distance(b)));

    final fallback = far
        ? closest!
        : (renting ? Repos.stations.nearestReturn() : Repos.stations.nearestReady()) ?? (cards.isEmpty ? all.first : cards.first);
    final defaultPick = cards.any((s) => s.id == fallback.id) || far ? fallback : (cards.isEmpty ? fallback : cards.first);
    final picked = reservation?.station ?? selected ?? defaultPick;
    final closedPick = !renting && selected != null && !isStationOpen(selected) ? selected : null;
    final accent = renting ? HomeCalm.returnBlue : BunoColors.primary;

    final special = reservation != null || closedPick != null || locationOff || far || cards.isEmpty;

    final topInset = MediaQuery.paddingOf(context).top;
    final bottom = _bottomHeight ?? (special ? 230 : MapTab.cardHeight + 70);
    final cardTop = size.height - HomeCalm.gutter - bottom;
    // Search row, gap, chips.
    final topBand = topInset + BunoSpace.s4 + 52 + BunoSpace.s3 + 38;
    final anchorY = topBand + (cardTop - topBand).clamp(0.0, double.infinity) * 0.62;

    return Stack(
      children: [
        Positioned.fill(
          child: HomeMap(
            key: _map,
            user: location.center,
            anchor: Offset(size.width / 2, anchorY),
            stations: shown,
            selected: picked,
            count: renting ? (s) => s.emptyCount : (s) => s.readyCount,
            accent: accent,
            focus: _focus,
            showUser: !locationOff,
            reservedLeft: reservation == null ? null : reservationSession.remaining,
            bottomInset: size.height - cardTop,
            onStation: (s) => _onStation(s, picked),
          ),
        ),
        // Black fade behind the search for readability.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: topBand + 40,
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF000000), Color(0xCC000000), Color(0x00000000)],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.only(top: BunoSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Row(
                      children: [
                        Expanded(child: _SearchField(onTap: _openSearch)),
                        const SizedBox(width: BunoSpace.s3),
                        MapRoundButton(icon: BunoIcons.list, label: tr('كل المحطات', 'All stations'), size: 52, onTap: _openList),
                      ],
                    ),
                  ),
                  const SizedBox(height: BunoSpace.s3),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Row(
                      children: [
                        for (final f in MapFilter.values) ...[
                          if (f.index > 0) const SizedBox(width: BunoSpace.s2),
                          _FilterChip(
                            label: f.label,
                            selected: f == filter,
                            onTap: () => setState(() => _filter = f == filter ? null : f),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: HomeCalm.gutter,
          child: HomeSizeReporter(
            onSize: (s) => _onBottomHeight(s.height),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: _side),
                    child: MapRoundButton(icon: BunoIcons.locate, label: tr('رجّعني لمكاني', 'Back to my location'), onTap: _recenter),
                  ),
                ),
                const SizedBox(height: BunoSpace.s3),
                if (special)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: HomeCalm.gutter),
                    child: HomeCard(
                      onHeight: (_) {},
                      child: _stateBody(
                        picked: picked,
                        reservation: reservation,
                        closedPick: closedPick,
                        locationOff: locationOff,
                        far: far ? closest : null,
                        location: location,
                        empty: cards.isEmpty,
                      ),
                    ),
                  )
                else
                  _cards(cards, picked, size.width, accent),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _cards(List<Station> cards, Station picked, double width, Color accent) {
    final fraction = ((MapTab.cardWidth + HomeCalm.gutter) / width).clamp(0.5, 1.0);
    final index = cards.indexWhere((s) => s.id == picked.id).clamp(0, cards.length - 1);
    if (_pager == null || _pagerFraction != fraction) {
      _pager?.dispose();
      _pager = PageController(viewportFraction: fraction, initialPage: index);
      _pagerFraction = fraction;
      _pagerIndex = index;
    } else if (index != _pagerIndex) {
      // Selected elsewhere (marker, search, list): bring its card in.
      _pagerIndex = index;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final pager = _pager;
        if (!mounted || pager == null || !pager.hasClients) return;
        _syncing = true;
        if (MediaQuery.of(context).disableAnimations) {
          pager.jumpToPage(index);
        } else {
          await pager.animateToPage(index, duration: BunoMotion.base, curve: BunoMotion.easing);
        }
        _syncing = false;
      });
    }
    return SizedBox(
      height: MapTab.cardHeight,
      child: PageView.builder(
        controller: _pager,
        padEnds: false,
        itemCount: cards.length,
        onPageChanged: (i) {
          _pagerIndex = i;
          if (_syncing) return;
          select(cards[i]);
        },
        itemBuilder: (context, i) {
          final s = cards[i];
          return Padding(
            padding: const EdgeInsetsDirectional.only(start: HomeCalm.gutter),
            child: MapStationCard(
              station: s,
              selected: s.id == picked.id,
              accent: accent,
              favorite: Repos.favorites.contains(s),
              onTap: () => _push(AppRoutes.station, s.code),
              onFavorite: () => _toggleFavorite(s),
              onDirections: () => _directions(s),
            ),
          );
        },
      ),
    );
  }

  Widget _stateBody({
    required Station picked,
    required Reservation? reservation,
    required Station? closedPick,
    required bool locationOff,
    required Station? far,
    required UserLocation location,
    required bool empty,
  }) {
    if (reservation != null) {
      return HomeReservedBody(
        reservation: reservation,
        remaining: reservationSession.remaining,
        onScan: _onScan,
        onCancel: _cancelReservation,
        onCountdown: () => _push(AppRoutes.reserved),
      );
    }
    if (closedPick != null) {
      return HomeClosedBody(
        station: closedPick,
        open: Repos.stations.nearestReady(),
        onTakeMe: select,
      );
    }
    if (locationOff) return HomeLocationOffBody(onEnable: location.requestAccess, onList: _openList);
    if (far != null) {
      return HomeNothingNearBody(
        station: far,
        meters: far.metersAway!,
        notifyOn: MapTab.nearbyAlert.value,
        onDirections: () => _directions(far),
        onNotify: _notifyNearby,
      );
    }
    return BunoText(
      tr('مفيش محطات بالفلتر ده', 'No stations match this filter'),
      textAlign: TextAlign.center,
      style: BunoType.body.copyWith(color: BunoDark.text_secondary),
    );
  }
}

/// A station card under the map (B2_Map): open and how far, the name, the
/// walk, favourite and directions, the bays and their legend. The selected
/// one has a border in [accent].
class MapStationCard extends StatelessWidget {
  const MapStationCard({
    super.key,
    required this.station,
    required this.selected,
    required this.accent,
    required this.favorite,
    required this.onTap,
    required this.onFavorite,
    required this.onDirections,
  });

  final Station station;
  final bool selected;
  final Color accent;
  final bool favorite;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final muted = BunoType.bodySm.copyWith(color: BunoDark.text_secondary);
    return BunoPressable(
      onTap: onTap,
      semanticLabel: tr(
        '${station.name}، ${station.readyCount} جاهز، ${station.emptyCount} فاضي، ${station.walkMinutes} د مشي',
        '${station.name}, ${station.readyCount} ready, ${station.emptyCount} free, ${station.walkMinutes} min walk',
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(BunoRadius.xxl),
          border: Border.all(color: selected ? accent : HomeCalm.cardLine, width: selected ? 1.5 : BunoStroke.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OpenStatusLine(station: station),
                      const SizedBox(height: 2),
                      BunoText(station.name, maxLines: 1, style: BunoType.h3.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const BunoIcon(BunoIcons.walk, size: BunoSize.iconSm, color: BunoDark.text_secondary),
                          const SizedBox(width: 4),
                          Flexible(child: BunoText(tr('${station.walkMinutes} د مشي', '${station.walkMinutes} min walk'), maxLines: 1, style: muted)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: BunoSpace.s2),
                BunoPressable(
                  onTap: onFavorite,
                  semanticLabel: favorite ? tr('شيل من المفضلة', 'Remove from favourites') : tr('ضيف للمفضلة', 'Add to favourites'),
                  child: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: BunoDark.elevated),
                    child: BunoHeart(on: favorite, offColor: BunoDark.text_primary),
                  ),
                ),
                const SizedBox(width: BunoSpace.s2),
                DirectionsButton(station: station, onTap: onDirections),
              ],
            ),
            const Spacer(),
            BayStrip(station: station),
            const SizedBox(height: 10),
            BayLegend(station: station),
          ],
        ),
      ),
    );
  }
}

/// Round button over the map (stations list, back to the user).
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({super.key, required this.icon, required this.label, required this.onTap, this.size = 46});

  final BunoIcons icon;
  final String label;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return BunoPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: BunoDark.surface,
          border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
        ),
        child: BunoIcon(icon, color: BunoDark.text_primary),
      ),
    );
  }
}

/// Looks like a search field; opens the search screen.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hint = tr('دوّر على محطة أو مكان', 'Search a station or place');
    return BunoPressable(
      onTap: onTap,
      semanticLabel: hint,
      child: Container(
        height: 52,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: HomeCalm.line, width: BunoStroke.hairline),
        ),
        child: Row(
          children: [
            const BunoIcon(BunoIcons.search, color: BunoDark.text_secondary),
            const SizedBox(width: 10),
            Expanded(
              child: ExcludeSemantics(
                child: Text(
                  hint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BunoType.body.copyWith(color: BunoDark.text_secondary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      child: BunoPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? BunoColors.primary : BunoDark.surface,
            borderRadius: BorderRadius.circular(BunoRadius.pill),
            border: Border.all(color: selected ? BunoColors.primary : HomeCalm.line, width: BunoStroke.hairline),
          ),
          child: Text(
            label,
            style: BunoType.bodySm.copyWith(
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: selected ? BunoDark.on_primary : BunoDark.text_primary,
            ),
          ),
        ),
      ),
    );
  }
}
