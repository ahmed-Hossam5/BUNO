import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart' show LatLng;

import '../../data/mock_map_places.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_settings.dart';
import '../../data/mock_station_info.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../theme/buno_tokens_ext.dart';
import '../../widgets/buno_text.dart';
import 'home_card.dart' show HomeCalm;
import 'home_state_bodies.dart' show shortStationName;
import 'station_parts.dart';

/// Home's map (Home_Calm references): Google Maps in a dark, label-free
/// style when the app is built with a key ([googleMapsKey]), else Esri dark
/// tiles darkened through flutter_map, or the drawn [MockMap] when tiles
/// can't load (offline, tests, or after a few tile errors). On top: one
/// round marker per station with a count, the [selected] one as a pill in
/// [accent], and the user's dot.
class HomeMap extends StatefulWidget {
  const HomeMap({
    super.key,
    required this.user,
    required this.anchor,
    required this.stations,
    required this.selected,
    required this.count,
    required this.accent,
    required this.bottomInset,
    this.onStation,
    this.focus,
    this.showUser = true,
    this.reservedLeft,
    this.route = true,
  });

  final LatLng user;

  /// The green walking route and its "🚶 3 د" chip to [selected].
  final bool route;

  /// Put under [anchor] instead of [user] (a place picked in search).
  final LatLng? focus;

  /// False when the location is unknown: no dot.
  final bool showUser;

  /// Time left on the bay held at [selected]: its pill turns amber with the
  /// countdown.
  final Duration? reservedLeft;

  /// Where the user's dot sits, in this widget's coordinates.
  final Offset anchor;
  final List<Station> stations;

  /// Drawn as a filled pill in [accent].
  final Station? selected;

  /// The number on each marker: ready units, or free return slots.
  final int Function(Station) count;

  /// Green while taking, blue while returning.
  final Color accent;

  /// Height covered by the bottom card; the attribution sits above it.
  final double bottomInset;
  final ValueChanged<Station>? onStation;

  /// False under `flutter test` (no network), so tests get [MockMap].
  static bool realTiles = !kIsWeb && !Platform.environment.containsKey('FLUTTER_TEST');

  /// Set after a few tiles fail; home keeps the mock map from then on.
  static final tilesFailed = ValueNotifier<bool>(false);

  /// From `--dart-define-from-file=secrets.json`; empty means no Google Maps.
  static const googleMapsKey = String.fromEnvironment('GOOGLE_MAPS_KEY');

  /// Real keys are 39 characters; anything shorter is a placeholder.
  static bool get hasGoogleKey => googleMapsKey.length >= 30;

  // Esri's dark grey canvas: free, no key (CARTO's now asks for one).
  static const _tileUrl = 'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}';
  static const _labelsUrl = 'https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}';
  static const _attribution = 'Powered by Esri · © OpenStreetMap contributors';

  /// Zoom that keeps nearby stations in the room above the user.
  static double zoomFor(double anchorY) =>
      (15.4 + math.log(math.max(anchorY, 1) / 350) / math.ln2).clamp(14, 16);

  static double _metersPerPx(double lat, double zoom) =>
      156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

  @override
  State<HomeMap> createState() => HomeMapState();
}

class HomeMapState extends State<HomeMap> {
  final _controller = MapController();
  Size _size = Size.zero;
  bool _ready = false;

  /// Cleared when the user pans; [recenter] sets it again. While set, the
  /// camera follows [HomeMap.user] as it moves.
  bool _following = true;

  /// The Google camera is moving because we moved it, not the user.
  bool _googleMoving = false;
  int _tileErrors = 0;

  gm.GoogleMapController? _google;

  /// The Google camera as it moves; null until it first moves.
  gm.CameraPosition? _camera;

  bool get _useGoogle => HomeMap.hasGoogleKey && HomeMap.realTiles && !MockSettings.simulateOffline.value;

  bool get _real => HomeMap.realTiles && !HomeMap.tilesFailed.value && !MockSettings.simulateOffline.value;

  double get _zoom => HomeMap.zoomFor(widget.anchor.dy);

  /// The point the camera keeps under [HomeMap.anchor].
  LatLng get _target => widget.focus ?? widget.user;

  /// Puts the user back under [HomeMap.anchor].
  void recenter() {
    _following = true;
    if (_useGoogle) return _googleMove();
    if (_ready && _real) _move();
  }

  // Google Maps pads its camera by [HomeMap.bottomInset] so its logo stays
  // above the sheet; its centre is the middle of the part left above it.
  Offset get _googleCenter => Offset(_size.width / 2, math.max(_size.height - widget.bottomInset, 0) / 2);

  /// Web Mercator, 0..1 across the world.
  static Offset _merc(LatLng p) {
    final s = math.sin(p.latitude * math.pi / 180);
    return Offset((p.longitude + 180) / 360, 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi));
  }

  static LatLng _unmerc(Offset m) {
    final n = math.pi - 2 * math.pi * m.dy;
    return LatLng(180 / math.pi * math.atan(0.5 * (math.exp(n) - math.exp(-n))), m.dx * 360 - 180);
  }

  static double _worldPx(double zoom) => 256 * math.pow(2, zoom).toDouble();

  gm.CameraPosition _googleHome() {
    final c = _unmerc(_merc(_target) - (widget.anchor - _googleCenter) / _worldPx(_zoom));
    return gm.CameraPosition(target: gm.LatLng(c.latitude, c.longitude), zoom: _zoom);
  }

  void _googleMove() {
    final google = _google;
    if (google == null) return;
    _googleMoving = true;
    google.animateCamera(gm.CameraUpdate.newCameraPosition(_googleHome()));
  }

  Widget _googleMap() {
    final camera = _camera ?? _googleHome();
    final target = _merc(LatLng(camera.target.latitude, camera.target.longitude));
    final world = _worldPx(camera.zoom);
    return Stack(
      children: [
        Positioned.fill(
          child: gm.GoogleMap(
            initialCameraPosition: _googleHome(),
            style: _googleDarkStyle,
            padding: EdgeInsets.only(bottom: widget.bottomInset),
            compassEnabled: false,
            mapToolbarEnabled: false,
            zoomControlsEnabled: false,
            myLocationButtonEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            buildingsEnabled: false,
            indoorViewEnabled: false,
            trafficEnabled: false,
            minMaxZoomPreference: const gm.MinMaxZoomPreference(12, 18),
            onMapCreated: (c) => _google = c,
            onCameraMoveStarted: () {
              if (!_googleMoving) _following = false;
            },
            onCameraMove: (p) => setState(() => _camera = p),
            onCameraIdle: () => _googleMoving = false,
          ),
        ),
        Positioned.fill(child: _overlay((p) => (_merc(p) - target) * world + _googleCenter)),
      ],
    );
  }

  void _move() => _controller.move(_centerFor(_zoom), _zoom);

  @override
  void didUpdateWidget(HomeMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final focused = oldWidget.focus != widget.focus;
    if (focused) _following = true;
    final moved = oldWidget.user != widget.user || focused;
    if (_useGoogle && (oldWidget.anchor != widget.anchor || oldWidget.bottomInset != widget.bottomInset || (moved && _following))) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _googleMove();
      });
    } else if ((oldWidget.anchor != widget.anchor || moved) && _following && _ready && _real) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _move();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Camera centre that puts the user on [HomeMap.anchor].
  LatLng _centerFor(double zoom) {
    final t = _target;
    final mpp = HomeMap._metersPerPx(t.latitude, zoom);
    final d = widget.anchor - _size.center(Offset.zero);
    final perDegLng = 111320 * math.cos(t.latitude * math.pi / 180);
    return LatLng(
      t.latitude + d.dy * mpp / 111320,
      t.longitude - d.dx * mpp / perDegLng,
    );
  }

  Widget _overlay(Offset Function(LatLng) project) => _Overlay(
        project: project,
        user: widget.user,
        stations: widget.stations,
        selected: widget.selected,
        count: widget.count,
        accent: widget.accent,
        onStation: widget.onStation,
        showUser: widget.showUser,
        reservedLeft: widget.reservedLeft,
        route: widget.route,
      );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _size = c.biggest;
      return ListenableBuilder(
        listenable: Listenable.merge([HomeMap.tilesFailed, MockSettings.simulateOffline]),
        builder: (context, _) {
          final zoom = _zoom;
          if (_useGoogle) return _googleMap();
          if (!_real) {
            _ready = false;
            final user = _target;
            final mpp = HomeMap._metersPerPx(user.latitude, zoom);
            final perDegLng = 111320 * math.cos(user.latitude * math.pi / 180);
            Offset project(LatLng p) => widget.anchor +
                Offset(
                  (p.longitude - user.longitude) * perDegLng / mpp,
                  -(p.latitude - user.latitude) * 111320 / mpp,
                );
            return Stack(
              children: [
                const Positioned.fill(child: CalmMap()),
                Positioned.fill(child: _overlay(project)),
              ],
            );
          }
          return FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _centerFor(zoom),
              initialZoom: zoom,
              minZoom: 12,
              maxZoom: 18,
              backgroundColor: HomeCalm.ground,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapReady: () {
                _ready = true;
                // The sheet may have been measured before the map was ready.
                if (_following) _move();
              },
              onPositionChanged: (_, gesture) {
                if (gesture) _following = false;
              },
            ),
            children: [
              TileLayer(
                urlTemplate: HomeMap._tileUrl,
                userAgentPackageName: 'com.buno.buno',
                maxNativeZoom: 16,
                // Darkens and desaturates Esri's grey to the calm ground.
                tileBuilder: (context, tile, _) => ColorFiltered(colorFilter: _darken, child: tile),
                errorTileCallback: (_, _, _) {
                  if (++_tileErrors >= 3) HomeMap.tilesFailed.value = true;
                },
              ),
              // Street names only, faint.
              TileLayer(
                urlTemplate: HomeMap._labelsUrl,
                userAgentPackageName: 'com.buno.buno',
                maxNativeZoom: 16,
                tileBuilder: (context, tile, _) => ColorFiltered(colorFilter: _faintLabels, child: tile),
              ),
              Builder(builder: (context) => _overlay(MapCamera.of(context).latLngToScreenOffset)),
              Align(
                alignment: AlignmentDirectional.bottomStart,
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: BunoSpace.s2, bottom: widget.bottomInset + BunoSpace.s1),
                  child: Text(
                    HomeMap._attribution,
                    textDirection: TextDirection.ltr,
                    style: BunoType.caption.copyWith(fontSize: 9, height: 1, color: BunoDark.text_disabled),
                  ),
                ),
              ),
            ],
          );
        },
      );
    });
  }
}

/// Google Maps style matching the calm map: near-black ground, quiet
/// roads, no labels, buildings, businesses or transit.
const _googleDarkStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#0b0d0c"}]},
  {"elementType": "labels", "stylers": [{"visibility": "off"}]},
  {"featureType": "administrative", "stylers": [{"visibility": "off"}]},
  {"featureType": "landscape.man_made", "elementType": "geometry", "stylers": [{"color": "#101312"}]},
  {"featureType": "poi", "stylers": [{"visibility": "off"}]},
  {"featureType": "poi.park", "elementType": "geometry", "stylers": [{"visibility": "on"}, {"color": "#0e1b13"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#191d1b"}]},
  {"featureType": "road.local", "elementType": "geometry", "stylers": [{"color": "#1c211e"}]},
  {"featureType": "road.arterial", "elementType": "labels.text.fill", "stylers": [{"visibility": "on"}, {"color": "#3a403c"}]},
  {"featureType": "road.highway", "elementType": "labels.text.fill", "stylers": [{"visibility": "on"}, {"color": "#3a403c"}]},
  {"featureType": "road", "elementType": "labels.text.stroke", "stylers": [{"visibility": "off"}]},
  {"featureType": "road", "elementType": "labels.icon", "stylers": [{"visibility": "off"}]},
  {"featureType": "transit", "stylers": [{"visibility": "off"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0c171b"}]}
]
''';

/// Esri's white labels down to the faint #3A403C.
const _faintLabels = ColorFilter.matrix([
  0.227, 0, 0, 0, 0,
  0, 0.251, 0, 0, 0,
  0, 0, 0.235, 0, 0,
  0, 0, 0, 0.8, 0,
]);

/// Grey at about 40% brightness with a faint green cast: Esri's ground
/// (~#1E) lands near #0B0D0B, its roads near #131715.
const _darken = ColorFilter.matrix([
  0.10, 0.21, 0.04, 0, 0,
  0.12, 0.25, 0.05, 0, 0,
  0.11, 0.23, 0.04, 0, 0,
  0, 0, 0, 1, 0,
]);

class _Overlay extends StatelessWidget {
  const _Overlay({
    required this.project,
    required this.user,
    required this.stations,
    required this.selected,
    required this.count,
    required this.accent,
    required this.onStation,
    required this.showUser,
    required this.reservedLeft,
    required this.route,
  });

  final bool route;
  final bool showUser;
  final Duration? reservedLeft;
  final Offset Function(LatLng) project;
  final LatLng user;
  final List<Station> stations;
  final Station? selected;
  final int Function(Station) count;
  final Color accent;
  final ValueChanged<Station>? onStation;

  static Widget _at(Offset o, Offset anchor, Widget child) => Positioned(
        left: o.dx,
        top: o.dy,
        child: FractionalTranslation(translation: anchor, child: child),
      );

  VoidCallback? _tap(Station s) => onStation == null ? null : () => onStation!(s);

  @override
  Widget build(BuildContext context) {
    final picked = selected;
    final pickedPlace = picked == null ? null : placeOf(picked);
    final userAt = project(user);
    final pinAt = pickedPlace == null ? null : project(pickedPlace);
    final drawRoute = route && showUser && pinAt != null && reservedLeft == null;
    return Stack(
      children: [
        if (drawRoute)
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: RoutePainter(from: userAt, to: pinAt, color: accent)))),
        if (drawRoute) _at(RoutePainter.chipAt(userAt, pinAt), const Offset(-0.5, -0.5), WalkChip(minutes: picked!.walkMinutes)),
        for (final s in stations)
          if (s.id != picked?.id && placeOf(s) != null)
            _at(
              project(placeOf(s)!),
              const Offset(-0.5, -0.5),
              HomeStationMarker(station: s, count: count(s), accent: accent, onTap: _tap(s)),
            ),
        if (showUser) _at(project(user), const Offset(-0.5, -0.5), const HomeUserDot()),
        if (picked != null && pickedPlace != null)
          _at(
            project(pickedPlace),
            const Offset(-0.5, -1),
            reservedLeft != null
                ? _ReservedPin(left: reservedLeft!, onTap: _tap(picked))
                : HomeSelectedPin(
                    // A new key replays the pop-in when the pick changes.
                    key: ValueKey(picked.id),
                    station: picked,
                    count: count(picked),
                    accent: accent,
                    onTap: _tap(picked),
                  ),
          ),
      ],
    );
  }
}

String _markerLabel(Station s, int count, Color accent) {
  final name = shortStationName(s.name);
  if (!isStationOpen(s)) return tr('$name، مقفولة دلوقتي', '$name, closed now');
  return accent == HomeCalm.returnBlue
      ? tr('$name، $count أماكن فاضية', '$name, $count free slots')
      : tr('$name، $count جاهزين', '$name, $count ready');
}

/// A station that isn't selected: 36pt dark circle with its count; a grey
/// × while it is closed.
class HomeStationMarker extends StatelessWidget {
  const HomeStationMarker({super.key, required this.station, required this.count, required this.accent, this.onTap});

  final Station station;
  final int count;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final closed = !isStationOpen(station);
    return Semantics(
      button: onTap != null,
      label: _markerLabel(station, count, accent),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        // 44pt touch target around the 36pt circle.
        child: SizedBox.square(
          dimension: BunoSize.touchMin,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: HomeCalm.marker,
                border: Border.all(color: HomeCalm.markerLine, width: 1.2),
              ),
              child: Text(
                closed ? '×' : '$count',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: BunoFonts.sora,
                  fontWeight: FontWeight.w600,
                  fontSize: closed ? 16 : 14,
                  height: 1,
                  color: closed || count == 0 ? BunoDark.text_disabled : accent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The selected station: a pill in [accent] with its name and the count in
/// a black circle, a soft halo, and a stem with a dot down to the station.
/// Pops in when the pick changes.
class HomeSelectedPin extends StatelessWidget {
  const HomeSelectedPin({super.key, required this.station, required this.count, required this.accent, this.onTap});

  final Station station;
  final int count;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final open = isStationOpen(station);
    final colour = open ? accent : BunoDark.text_disabled;
    final still = MediaQuery.of(context).disableAnimations;
    return Semantics(
      button: onTap != null,
      selected: true,
      label: _markerLabel(station, count, accent),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 1 : 0.6, end: 1),
          duration: still ? Duration.zero : BunoMotion.base,
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Transform.scale(scale: t, alignment: Alignment.bottomCenter, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colour.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(BunoRadius.pill),
                ),
                child: Container(
                  height: 44,
                  padding: const EdgeInsetsDirectional.only(start: 16, end: 6),
                  decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(BunoRadius.pill)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 140),
                        child: Text(
                          shortStationName(station.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BunoType.body.copyWith(fontWeight: FontWeight.w700, height: 1.2, color: BunoDark.on_primary),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(shape: BoxShape.circle, color: BunoDark.background),
                        child: Text(
                          open ? '$count' : '×',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: BunoFonts.sora,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                            height: 1,
                            color: colour,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(width: 2, height: 14, color: colour),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(shape: BoxShape.circle, color: colour),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The held bay's station (reference 112): "محجوزك 9:42" in amber, a stem
/// down to the station.
class _ReservedPin extends StatelessWidget {
  const _ReservedPin({required this.left, this.onTap});

  final Duration left;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = left.inMinutes, s = (left.inSeconds % 60).toString().padLeft(2, '0');
    const colour = BunoColors.warning;
    return Semantics(
      button: onTap != null,
      label: tr('محجوزك، فاضل $m دقيقة', 'Your reservation, $m min left'),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(BunoRadius.pill)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BunoText(
                    tr('محجوزك', 'Held'),
                    style: BunoType.bodySm.copyWith(fontWeight: FontWeight.w700, color: BunoDark.on_primary),
                  ),
                  const SizedBox(width: BunoSpace.s2),
                  Text(
                    '$m:$s',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: BunoFonts.sora,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                      height: 1,
                      color: BunoDark.on_primary,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 2, height: 8, color: colour),
          ],
        ),
      ),
    );
  }
}

/// The user: an 18pt white dot with a dark edge and a thin green ring,
/// inside a faint 60pt green circle.
class HomeUserDot extends StatelessWidget {
  const HomeUserDot({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tr('مكانك', 'Your location'),
      excludeSemantics: true,
      child: Container(
        width: 60,
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: BunoColors.primary.withValues(alpha: 0.08)),
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: BunoColors.primary,
            border: Border.all(color: BunoColors.primary, width: 2),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BunoDark.text_primary,
              border: Border.all(color: HomeCalm.ground, width: 3),
            ),
          ),
        ),
      ),
    );
  }
}
