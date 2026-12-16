import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../app_routes.dart';
import '../../data/home_debug.dart';
import '../../data/mock_exam.dart';
import '../../data/mock_favorites.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_settings.dart';
import '../../data/mock_sos.dart';
import '../../data/mock_wrapped.dart';
import '../../data/notification_store.dart';
import '../../data/phone_battery.dart';
import '../../data/repositories.dart';
import '../../data/user_location.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_charge_ring.dart';
import '../../widgets/buno_icon.dart';
import '../../widgets/buno_logo.dart';
import '../../widgets/buno_pressable.dart';
import '../../widgets/buno_text.dart';
import '../../widgets/buno_text_link.dart';
import '../exam/exam_cards.dart';
import '../history/history_screen.dart' show tripDay;
import '../shell/main_shell.dart';
import '../sos/sos_screen.dart' show openSos;
import '../wrapped/wrapped_banner.dart';
import 'home_card.dart';
import 'home_map.dart' show HomeSelectedPin, HomeUserDot;
import 'home_state_bodies.dart' show shortStationName;
import 'home_top_bar.dart' show HomeBatteryPill, HomeBellButton;
import 'station_parts.dart';

/// What home leads with, from the phone battery and the rental.
enum HomeMode {
  /// 20% or more (or unreadable): nearest station.
  calm,

  /// Below [HomeScreen.reserveBelow] and not charging: offers to reserve.
  low,

  /// Charging while a Buno unit is rented.
  buno,
}

/// الرئيسية (B2_Home), scrollable: logo and bell, the phone battery,
/// the nearest station with a small map preview (or, while renting, the
/// blue rental card), favourite stations and the last trip. The preview
/// and the favourites open الخريطة with that station selected. Debug
/// builds: long-press the logo to flip between taking and renting.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.exam = false});

  /// Shows the exam-week cards whatever [MockSettings.examMode] says.
  final bool exam;

  /// Below this charge (and not charging) home offers to reserve a unit.
  static const reserveBelow = 20;

  static HomeMode modeFor(BatteryReading r, {required bool renting}) {
    if (r.charging && renting) return HomeMode.buno;
    final p = r.percent;
    if (p != null && p < reserveBelow && !r.charging) return HomeMode.low;
    return HomeMode.calm;
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _gutter = 16.0;

  /// Ticks the rental timer every second while renting.
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    HomeDebug.renting.addListener(_onRental);
    rentalSession.addListener(_onRental);
    _syncTicker();
  }

  @override
  void dispose() {
    HomeDebug.renting.removeListener(_onRental);
    rentalSession.removeListener(_onRental);
    _ticker?.cancel();
    super.dispose();
  }

  void _onRental() {
    if (!mounted) return;
    // Other screens change the rental while building (e.g. /release starts
    // the unlock); rebuild after that frame.
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _onRental());
      return;
    }
    _syncTicker();
    setState(() {});
  }

  void _syncTicker() {
    if (HomeDebug.isRenting) {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _push(String route, [Object? arguments]) =>
      Navigator.of(context).pushNamed(route, arguments: arguments);

  void _showOnMap(Station s) {
    final shell = MainShell.maybeOf(context);
    if (shell != null) {
      shell.showStation(s);
    } else {
      Navigator.of(
        context,
      ).pushReplacementNamed(AppRoutes.map, arguments: s.code);
    }
  }

  void _onStudyNight() {
    studyNight.start();
    _push(AppRoutes.examNight);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      body: ListenableBuilder(
        listenable: Listenable.merge([
          PhoneBattery.shared,
          sosSession,
          MockSettings.examMode,
          studyNight,
          MockSettings.wrappedNow,
          MockWrapped.dismissed,
          NotificationStore.shared,
          Repos.favorites,
          UserLocation.shared,
          reservationSession,
        ]),
        builder: (context, _) => _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final reading = PhoneBattery.shared.reading;
    final renting = HomeDebug.isRenting;
    final mode = HomeScreen.modeFor(reading, renting: renting);
    final exam = widget.exam || MockSettings.examMode.value;
    final wrapped = MockWrapped.bannerVisible;
    final nearest = Repos.stations.nearestReady() ?? Repos.stations.all.first;
    final favorites = Repos.favorites.stations;
    final trips = rentalSession.history;

    Widget logo = const BunoLogo(height: 34, glow: false);
    if (kDebugMode) {
      logo = GestureDetector(
        onLongPress: () => HomeDebug.setRenting(!renting),
        behavior: HitTestBehavior.opaque,
        child: logo,
      );
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          _gutter,
          BunoSpace.s4,
          _gutter,
          BunoSpace.s6,
        ),
        children: [
          Row(
            children: [
              logo,
              const Spacer(),
              HomeBellButton(
                unread: NotificationStore.shared.hasUnread,
                onTap: () => _push(AppRoutes.notifications),
              ),
            ],
          ),
          const SizedBox(height: BunoSpace.s4),
          _BatteryCard(
            reading: reading,
            onReserve: mode == HomeMode.low && !renting
                ? () => _push(
                    reservationSession.current == null
                        ? AppRoutes.reserve
                        : AppRoutes.reserved,
                  )
                : null,
            onAskFriend:
                mode == HomeMode.low &&
                    !renting &&
                    (sosSession.canSendToday ||
                        sosSession.state != SosState.idle)
                ? () => openSos(context)
                : null,
          ),
          const SizedBox(height: BunoSpace.s3),
          if (!renting && wrapped) ...[
            WrappedBanner(onOpen: () => _push(AppRoutes.wrapped)),
            const SizedBox(height: BunoSpace.s3),
          ],
          if (!renting && exam) ...[
            ExamHomeCards(onNight: _onStudyNight),
            const SizedBox(height: BunoSpace.s3),
          ],
          if (renting)
            HomeCard(
              onHeight: (_) {},
              child: HomeReturnBody(
                elapsed: HomeDebug.elapsed,
                station: Repos.stations.nearestReturn(),
                nearest: true,
                onReturn: () => _push(AppRoutes.returnUnit),
              ),
            )
          else
            _NearestCard(
              station: nearest,
              onOpen: () => _showOnMap(nearest),
              onDirections: () => _push(AppRoutes.stations, nearest.code),
            ),
          if (favorites.isNotEmpty) ...[
            const SizedBox(height: BunoSpace.s5),
            Row(
              children: [
                Expanded(
                  child: BunoText(
                    tr('محطاتك المفضلة', 'Your favourite stations'),
                    maxLines: 1,
                    style: BunoType.h3.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                BunoTextLink(
                  tr('الكل', 'All'),
                  color: BunoColors.primary,
                  onTap: () => _push(AppRoutes.favorites),
                ),
              ],
            ),
            const SizedBox(height: BunoSpace.s2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  for (final (i, s) in favorites.indexed) ...[
                    if (i > 0) const SizedBox(width: BunoSpace.s2),
                    _FavoriteChip(station: s, onTap: () => _showOnMap(s)),
                  ],
                ],
              ),
            ),
          ],
          if (trips.isNotEmpty) ...[
            const SizedBox(height: BunoSpace.s4),
            _LastTripCard(
              trip: trips.first,
              onTrips: () => _push(AppRoutes.history),
            ),
          ],
        ],
      ),
    );
  }
}

/// Card outline shared by home's cards.
BoxDecoration get _cardDecoration => BoxDecoration(
  color: BunoDark.surface,
  borderRadius: BorderRadius.circular(BunoRadius.xxl),
  border: Border.all(color: HomeCalm.cardLine, width: BunoStroke.hairline),
);

/// The phone's live battery in a ring, and what it means.
class _BatteryCard extends StatelessWidget {
  const _BatteryCard({required this.reading, this.onReserve, this.onAskFriend});

  final BatteryReading reading;

  /// Phone low: "احجزلي بونو".
  final VoidCallback? onReserve;

  /// Phone low: "اطلب من صاحبك".
  final VoidCallback? onAskFriend;

  @override
  Widget build(BuildContext context) {
    final percent = reading.percent;
    final color = HomeBatteryPill.colorFor(percent);
    final title = switch (percent) {
      null => tr('مش قادرين نقرا البطارية', "Can't read your battery"),
      >= 50 => tr('موبايلك شحنه كويس', 'Your phone is well charged'),
      >= 20 => tr('قرب يخلص', 'Running low'),
      _ => tr('اشحن دلوقتي', 'Charge now'),
    };
    return Semantics(
      container: true,
      label: percent == null
          ? tr('شحن موبايلك مش معروف', "Your phone's charge is unknown")
          : reading.charging
          ? tr(
              'شحن موبايلك $percent%، بيشحن',
              "Your phone's charge is $percent%, charging",
            )
          : tr('شحن موبايلك $percent%', "Your phone's charge is $percent%"),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: BunoSpace.s5,
          vertical: BunoSpace.s4,
        ),
        decoration: _cardDecoration,
        child: Row(
          crossAxisAlignment: onReserve != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            BunoChargeRing(
              progress: (percent ?? 0) / 100,
              size: 64,
              strokeWidth: 6,
              color: color,
              child: Text(
                percent == null ? '--%' : '$percent%',
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: BunoFonts.sora,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  height: 1,
                  color: BunoDark.text_primary,
                ),
              ),
            ),
            const SizedBox(width: BunoSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BunoText(
                    title,
                    maxLines: 1,
                    style: BunoType.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: percent != null && percent < 50
                          ? color
                          : BunoDark.text_primary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  BunoText(
                    tr(
                      'هنبلغك بأقرب محطة لو قل عن 20%',
                      "We'll show you the nearest station below 20%",
                    ),
                    maxLines: 2,
                    style: BunoType.bodySm.copyWith(
                      color: BunoDark.text_secondary,
                    ),
                  ),
                  if (onReserve != null) ...[
                    const SizedBox(height: BunoSpace.s3),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: BunoPressable(
                        onTap: onReserve,
                        semanticLabel: tr('احجزلي بونو', 'Reserve me a Buno'),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: BunoSize.touchMin),
                          padding: const EdgeInsets.symmetric(horizontal: BunoSpace.s4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: BunoColors.primary,
                            borderRadius: BorderRadius.circular(BunoRadius.pill),
                          ),
                          child: BunoText(
                            tr('احجزلي بونو', 'Reserve me a Buno'),
                            style: BunoType.bodySm.copyWith(color: BunoDark.on_primary, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (onAskFriend != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: BunoTextLink(
                        tr('اطلب من صاحبك', 'Ask a friend'),
                        onTap: onAskFriend!,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The nearest station: a still map preview with the walk to it, then its
/// name, directions and bays. The preview opens الخريطة on it.
class _NearestCard extends StatelessWidget {
  const _NearestCard({
    required this.station,
    required this.onOpen,
    required this.onDirections,
  });

  final Station station;
  final VoidCallback onOpen;
  final VoidCallback onDirections;

  static const _previewHeight = 178.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BunoPressable(
            onTap: onOpen,
            semanticLabel: tr(
              'افتح ${station.name} على الخريطة',
              'Open ${station.name} on the map',
            ),
            child: SizedBox(
              height: _previewHeight,
              child: LayoutBuilder(
                builder: (context, c) {
                  final w = c.maxWidth;
                  // Fixed spots, as in the reference: user low on the left,
                  // the station up on the right.
                  final user = Offset(w * 0.31, _previewHeight * 0.69);
                  final pin = Offset(w * 0.66, _previewHeight * 0.46);
                  return ExcludeSemantics(
                    child: Stack(
                      children: [
                        const Positioned.fill(child: CalmMap(labels: false)),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: RoutePainter(
                              from: user,
                              to: pin,
                              color: BunoColors.primary,
                            ),
                          ),
                        ),
                        _at(
                          user,
                          const Offset(-0.5, -0.5),
                          const HomeUserDot(),
                        ),
                        _at(
                          RoutePainter.chipAt(user, pin),
                          const Offset(-0.5, -0.5),
                          WalkChip(minutes: station.walkMinutes),
                        ),
                        _at(
                          pin,
                          const Offset(-0.5, -1),
                          HomeSelectedPin(
                            station: station,
                            count: station.readyCount,
                            accent: BunoColors.primary,
                          ),
                        ),
                        // Fades the preview into the card.
                        const Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 36,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  BunoCalmColors.previewFadeStart,
                                  BunoDark.surface,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              BunoSpace.s5,
              BunoSpace.s2,
              BunoSpace.s5,
              BunoSpace.s5,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OpenStatusLine(
                            station: station,
                            prefix: tr('أقرب محطة', 'Nearest station'),
                          ),
                          BunoText(
                            station.name,
                            maxLines: 1,
                            style: BunoType.h2.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: BunoSpace.s3),
                    DirectionsButton(
                      station: station,
                      onTap: onDirections,
                      label: tr('اتجاهات', 'Directions'),
                    ),
                  ],
                ),
                const SizedBox(height: BunoSpace.s4),
                BayStrip(station: station),
                const SizedBox(height: BunoSpace.s3),
                BayLegend(station: station, forReturn: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _at(Offset o, Offset anchor, Widget child) => Positioned(
    left: o.dx,
    top: o.dy,
    child: FractionalTranslation(translation: anchor, child: child),
  );
}

/// "المكتبة · 3" with a dot: green while it has units, grey without.
class _FavoriteChip extends StatelessWidget {
  const _FavoriteChip({required this.station, required this.onTap});

  final Station station;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name =
        favoriteStations.labelOf(station) ?? shortStationName(station.name);
    final has = station.readyCount > 0;
    return BunoPressable(
      onTap: onTap,
      semanticLabel: tr(
        '$name، ${station.readyCount} جاهزين',
        '$name, ${station.readyCount} ready',
      ),
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: BunoDark.surface,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: HomeCalm.cardLine,
            width: BunoStroke.hairline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: has ? BunoColors.primary : BunoDark.text_disabled,
              ),
            ),
            const SizedBox(width: 10),
            BunoText(
              '$name · ${station.readyCount}',
              maxLines: 1,
              style: BunoType.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// "آخر رحلة": when, how long, the cost placeholder, and "رحلاتي".
class _LastTripCard extends StatelessWidget {
  const _LastTripCard({required this.trip, required this.onTrips});

  final FinishedTrip trip;
  final VoidCallback onTrips;

  static String _length(Duration d) {
    final h = d.inHours, m = d.inMinutes % 60;
    return h > 0
        ? tr(
            '$h:${m.toString().padLeft(2, '0')} س',
            '$h:${m.toString().padLeft(2, '0')} h',
          )
        : tr('$m د', '$m min');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(BunoSpace.s4),
      decoration: _cardDecoration,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BunoColors.primary.withValues(alpha: 0.12),
            ),
            child: const BunoIcon(BunoIcons.history, color: BunoColors.primary),
          ),
          const SizedBox(width: BunoSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BunoText(
                  tr('آخر رحلة', 'Last trip'),
                  style: BunoType.title.copyWith(fontWeight: FontWeight.w700),
                ),
                BunoText(
                  '${tripDay(trip.endedAt)} · ${_length(trip.duration)} · ${tr('[السعر]', '[Price]')}',
                  maxLines: 1,
                  style: BunoType.bodySm.copyWith(
                    color: BunoDark.text_secondary,
                  ),
                ),
              ],
            ),
          ),
          BunoTextLink(
            tr('رحلاتي', 'My trips'),
            color: BunoColors.primary,
            onTap: onTrips,
          ),
        ],
      ),
    );
  }
}
