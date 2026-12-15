import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../app_routes.dart';
import '../../data/home_debug.dart';
import '../../data/mock_rental.dart';
import '../../data/mock_settings.dart';
import '../../data/mock_station_info.dart';
import '../../data/notification_service.dart';
import '../../data/repositories.dart';
import '../../data/user_location.dart';
import '../../data/widget_bridge.dart';
import '../../l10n/buno_locale.dart';
import '../../theme/buno_tokens.dart';
import '../../widgets/buno_bottom_nav.dart';
import '../../widgets/buno_icon.dart';
import '../home/home_screen.dart';
import '../map/map_tab.dart';
import '../profile/profile_screen.dart';
import '../wallet/insufficient_balance_sheet.dart' show blockedByBalance;
import '../wallet/wallet_screen.dart';

/// The app's four tabs, in nav order (right to left in Arabic).
enum MainTab { home, map, wallet, profile }

/// Debug "Home states" (🧪 Test): opens the app in one of the home card
/// states with mock data, whatever the real location, rental and
/// reservation. Renting opens الرئيسية; the rest open الخريطة.
enum HomeDebugState {
  normal,
  locationOff,
  nothingNear,
  reserved,
  stationClosed,
  renting;

  String get label => switch (this) {
        normal => 'Normal',
        locationOff => 'Location off',
        nothingNear => 'Nothing near',
        reserved => 'Reserved',
        stationClosed => 'Station closed',
        renting => 'Renting',
      };

  MainTab get tab => this == renting ? MainTab.home : MainTab.map;
}

/// The tabs (B2_Home, B2_Map): الرئيسية / الخريطة / [امسح] / المحفظة /
/// حسابي. Tabs keep their state while switching (each is built once, on
/// first visit). The raised scan button opens the scanner from any tab,
/// or the return scan while renting.
class MainShell extends StatefulWidget {
  const MainShell({super.key, this.tab = MainTab.home, this.selectCode, this.debugState, this.exam = false});

  final MainTab tab;

  /// Station to select on الخريطة, by code.
  final String? selectCode;
  final HomeDebugState? debugState;

  /// Shows the exam-week cards on الرئيسية whatever the setting says.
  final bool exam;

  /// The shell around [context], if any.
  static MainShellState? maybeOf(BuildContext context) => context.findAncestorStateOfType<MainShellState>();

  static List<BunoNavItem> get navItems => [
        BunoNavItem(icon: BunoIcons.home, label: tr('الرئيسية', 'Home')),
        BunoNavItem(icon: BunoIcons.map, label: tr('الخريطة', 'Map')),
        BunoNavItem(icon: BunoIcons.wallet, label: tr('المحفظة', 'Wallet')),
        BunoNavItem(icon: BunoIcons.profile, label: tr('حسابي', 'Profile')),
      ];

  @override
  State<MainShell> createState() => MainShellState();
}

class MainShellState extends State<MainShell> {
  late MainTab _tab = widget.debugState?.tab ?? widget.tab;
  late final _visited = {_tab};

  /// Station the map should select, and a counter so the same one twice
  /// still counts.
  late String? _mapCode = widget.selectCode;
  var _mapRequest = 0;

  MainTab get tab => _tab;

  @override
  void initState() {
    super.initState();
    final debug = widget.debugState;
    if (debug != null) _applyDebug(debug);
    rentalSession.addListener(_rebuild);
    HomeDebug.renting.addListener(_rebuild);
    // First home after login: ask for notifications (once), then open a
    // notification or widget tap that launched the app.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await NotificationService.shared.askPermissionOnce();
      NotificationService.shared.openPendingLaunch();
      WidgetBridge.shared.openPendingLaunch();
    });
  }

  @override
  void dispose() {
    rentalSession.removeListener(_rebuild);
    HomeDebug.renting.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (!mounted) return;
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) => _rebuild());
      return;
    }
    setState(() {});
  }

  /// Mock setup for [HomeDebugState]; [HomeDebugState.normal] clears it.
  void _applyDebug(HomeDebugState state) {
    final location = UserLocation.shared;
    reservationSession.cancel();
    location.debugOverride();
    HomeDebug.setRenting(false);
    switch (state) {
      case HomeDebugState.normal:
        HomeDebug.reset();
      case HomeDebugState.locationOff:
        location.debugOverride(off: true);
      case HomeDebugState.nothingNear:
        // 8 km north of the stations: the far one is the nearest, ~4 km.
        location.debugOverride(at: _north(location.origin, 8000));
      case HomeDebugState.reserved:
        final station = Repos.stations.nearestReady();
        if (station != null) reservationSession.reserve(station);
      case HomeDebugState.stationClosed:
        _mapCode = Repos.stations.all
            .firstWhere((s) => stationInfo(s).closedReason != null, orElse: () => Repos.stations.all.first)
            .code;
      case HomeDebugState.renting:
        HomeDebug.setRenting(true);
    }
  }

  static LatLng _north(LatLng from, double meters) => offsetBy(from, 0, meters);

  void showTab(MainTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _visited.add(tab);
    });
  }

  /// الخريطة with [station] selected.
  void showStation(Station station) {
    setState(() {
      _tab = MainTab.map;
      _visited.add(MainTab.map);
      _mapCode = station.code;
      _mapRequest++;
    });
  }

  void _onScan() {
    // Not enough to rent: the top-up sheet instead of the scanner.
    if (!MockSettings.simulateOffline.value && blockedByBalance(context)) return;
    final route = HomeDebug.isRenting
        ? AppRoutes.returnUnit
        : MockSettings.simulateOffline.value
            ? AppRoutes.offline
            : AppRoutes.scan;
    Navigator.of(context).pushNamed(route);
  }

  Widget _page(MainTab tab) => switch (tab) {
        MainTab.home => HomeScreen(exam: widget.exam),
        MainTab.map => MapTab(selectCode: _mapCode, selectRequest: _mapRequest),
        MainTab.wallet => const WalletScreen(),
        MainTab.profile => const ProfileScreen(),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BunoDark.background,
      // The body runs under the scan circle's see-through overhang.
      extendBody: true,
      body: Builder(builder: (context) {
        // Only the map runs under the scan circle; the other tabs end
        // above it so nothing hides behind it.
        final full = MediaQuery.paddingOf(context).bottom;
        final bottom = _tab == MainTab.map ? full - BunoBottomNav.scanOverhang : full;
        return Padding(
          padding: EdgeInsets.only(bottom: bottom < 0 ? 0 : bottom),
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: IndexedStack(
              index: _tab.index,
              children: [
                for (final t in MainTab.values)
                  // Off-screen tabs don't tick or take focus.
                  TickerMode(
                    enabled: t == _tab,
                    child: _visited.contains(t) ? _page(t) : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        );
      }),
      bottomNavigationBar: BunoBottomNav(
        items: MainShell.navItems,
        currentIndex: _tab.index,
        onSelected: (i) => showTab(MainTab.values[i]),
        scan: BunoNavScan(label: tr('امسح', 'Scan'), onTap: _onScan),
      ),
    );
  }
}
