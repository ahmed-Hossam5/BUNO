import 'package:flutter/material.dart';

import 'data/mock_rental.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/auth/verify_code_screen.dart';
import 'screens/history/history_screen.dart';
import 'screens/home/home_screen.dart';
import 'screens/onboarding/onboarding_screen.dart';
import 'screens/placeholder_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/rental/active_rental_screen.dart';
import 'screens/rental/receipt_screen.dart';
import 'screens/rental/release_screen.dart';
import 'screens/rental/report_screen.dart';
import 'screens/rental/return_done_screen.dart';
import 'screens/rental/return_screen.dart';
import 'screens/rental/unlocking_screen.dart';
import 'screens/scan/scan_code_screen.dart';
import 'screens/scan/scan_screen.dart';
import 'screens/station/confirm_screen.dart';
import 'screens/station/station_screen.dart';
import 'screens/stations/stations_screen.dart';
import 'screens/wallet/wallet_screen.dart';

/// Route names. `flutter run --route <name>` (or `/#<name>` on web) opens a
/// screen directly.
class AppRoutes {
  AppRoutes._();

  static const home = '/';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const signup = '/signup';
  static const verify = '/verify';
  static const rental = '/rental';
  static const wallet = '/wallet';
  static const profile = '/profile';
  static const scan = '/scan';
  static const scanCode = '/scan/code';

  /// Takes the scanned or typed station code as `arguments` (String).
  static const station = '/station';

  /// Takes `(Station, int bayIndex)` as `arguments`; without them, the best
  /// bay of the first mock station.
  static const confirm = '/confirm';

  /// Follows [rentalSession] while the bay unlocks, then replaces itself
  /// with [release].
  static const unlocking = '/unlocking';

  /// The bay is open; "خدتها" starts the rental and opens [rental].
  static const release = '/release';

  /// Problem report, from /rental and /return; send pops back.
  static const report = '/report';

  /// How to return the unit; the debug-only simulate link opens [returnDone].
  static const returnUnit = '/return';

  /// The unit is back; its button replaces it with [receipt].
  static const returnDone = '/return/done';

  /// "تمام" resets [rentalSession] and goes home. With a [FinishedTrip] as
  /// `arguments` it shows that past trip and "تمام" pops back.
  static const receipt = '/receipt';

  /// Every station on a map or in a list. Takes a station code (String) as
  /// `arguments` to preselect on the map.
  static const stations = '/stations';

  /// Finished trips (رحلاتي tab).
  static const history = '/history';

  /// Placeholder until 16_topup is built. Takes the amount (int) as `arguments`.
  static const topup = '/topup';

  /// Bottom-nav tabs, in nav order. `null` = not built yet.
  static const List<String?> tabs = [home, history, wallet, profile];

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final Widget? page = switch (settings.name) {
      home => const HomeScreen(),
      onboarding => const OnboardingScreen(),
      login => const LoginScreen(),
      signup => const SignupScreen(),
      verify => const VerifyCodeScreen(),
      rental => const ActiveRentalScreen(),
      wallet => const WalletScreen(),
      profile => const ProfileScreen(),
      scan => const ScanScreen(),
      scanCode => const ScanCodeScreen(),
      station => StationScreen(code: settings.arguments as String?),
      confirm => switch (settings.arguments) {
          (Station s, int bay) => ConfirmScreen(station: s, bayIndex: bay),
          _ => ConfirmScreen(
              station: mockStations.first,
              bayIndex: mockStations.first.bestBayIndex!,
            ),
        },
      unlocking => const UnlockingScreen(),
      release => const ReleaseScreen(),
      report => const ReportScreen(),
      returnUnit => const ReturnScreen(),
      returnDone => const ReturnDoneScreen(),
      receipt => ReceiptScreen(trip: settings.arguments as FinishedTrip?),
      stations => StationsScreen(selectCode: settings.arguments as String?),
      history => const HistoryScreen(),
      topup => PlaceholderScreen(
          title: 'شحن الرصيد',
          detail: settings.arguments is int ? '${settings.arguments} ج.م' : null,
        ),
      _ => null,
    };
    if (page == null) return null;
    // Switching tabs is instant, like a tab bar; everything else slides.
    if (tabs.contains(settings.name)) {
      return PageRouteBuilder<void>(
        settings: settings,
        pageBuilder: (_, _, _) => page,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      );
    }
    return MaterialPageRoute<void>(settings: settings, builder: (_) => page);
  }

  /// Bottom-nav handler shared by the tab screens.
  static void goToTab(BuildContext context, int index, int current) {
    if (index == current) return;
    final name = tabs[index];
    if (name == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
          content: Text('الشاشة دي هتكون جاهزة قريب'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ));
      return;
    }
    Navigator.of(context).pushReplacementNamed(name);
  }

  /// Leaves the auth flow for the app, clearing the back stack.
  static void enterApp(BuildContext context) =>
      Navigator.of(context).pushNamedAndRemoveUntil(home, (_) => false);
}
