import 'package:buno/app_routes.dart';
import 'package:buno/data/mock_settings.dart';
import 'package:buno/data/notification_service.dart';
import 'package:buno/data/notification_store.dart';
import 'package:buno/l10n/buno_locale.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/account/notifications_screen.dart';
import 'package:buno/screens/account/test_notifications_screen.dart';
import 'package:buno/screens/home/home_top_bar.dart';
import 'package:buno/screens/profile/profile_screen.dart';
import 'package:buno/screens/home/home_map.dart';
import 'package:buno/screens/map/map_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'home_screen_test.dart' show loadBunoFonts;
import 'reduced_motion.dart';

Future<void> _pumpRoute(WidgetTester tester, Size size, String route) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(BunoApp(key: UniqueKey()));
  await tester.pumpAndSettle();
  tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(route);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

Finder get _unread => find.bySemanticsLabel(RegExp('غير مقروء'));

void main() {
  setUpAll(loadBunoFonts);
  setUp(useFakeBattery);
  setUp(useReducedMotion);
  setUp(useFakeScanCamera);
  setUp(MockSettings.reset);
  setUp(() => NotificationStore.shared.debugReset());
  tearDown(BunoLocale.reset);

  const sizes = [
    Size(390, 844),
    Size(375, 667),
    Size(360, 640),
    Size(320, 568),
    Size(430, 932),
    Size(412, 915),
  ];

  for (final size in sizes) {
    testWidgets('/notifications header separates English actions at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      BunoLocale.current.value = BunoLocale.english;
      await _pumpRoute(tester, size, AppRoutes.notifications);
      expect(tester.takeException(), isNull);
      final title = tester.getRect(find.text('Notifications'));
      final action = tester.getRect(find.text('Mark all read'));
      expect(action.top, greaterThanOrEqualTo(title.bottom));
    });

    testWidgets('/notifications: no overflow and RTL at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      await _pumpRoute(tester, size, AppRoutes.notifications);
      expect(find.byType(NotificationsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(Directionality.of(tester.element(find.text('الإشعارات'))), TextDirection.rtl);
    });
  }

  testWidgets('seeded like N4: sections, two unread, filters', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.notifications);
    expect(find.text('النهارده'), findsOneWidget);
    expect(find.text('قبل كده'), findsOneWidget);
    expect(find.textContaining('موبايلك', findRichText: true), findsOneWidget);
    expect(_unread, findsNWidgets(2));

    await _tapText(tester, 'المحفظة');
    expect(find.text('رصيدك قليل'), findsOneWidget);
    expect(find.textContaining('موبايلك', findRichText: true), findsNothing);
    expect(find.text('خدت بونو'), findsNothing);

    await _tapText(tester, 'الرحلات');
    expect(find.text('خدت بونو'), findsOneWidget);
    expect(find.text('رصيدك قليل'), findsNothing);

    await _tapText(tester, 'الكل');
    expect(find.text('رصيدك قليل'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swipe deletes; empty state after clearing', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.notifications);
    final before = NotificationStore.shared.items.length;
    await tester.drag(find.text('خدت بونو'), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.text('خدت بونو'), findsNothing);
    expect(NotificationStore.shared.items.length, before - 1);

    NotificationStore.shared.clear();
    await tester.pumpAndSettle();
    expect(find.text('مفيش إشعارات لسه'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a fired notification lands in the list (in English too)', (tester) async {
    await NotificationService.shared.walletLow();
    expect(NotificationStore.shared.items.first.kind, NoticeKind.walletLow);
    expect(NotificationStore.shared.items.first.read, isFalse);

    BunoLocale.current.value = BunoLocale.english;
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.notifications);
    expect(NotificationStore.shared.items.where((n) => n.kind == NoticeKind.walletLow).length, 2);
    expect(find.text('Low balance'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home bell shows the dot and opens the list', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.home);
    expect(tester.widget<HomeBellButton>(find.byType(HomeBellButton)).unread, isTrue);
    await tester.tap(find.byType(HomeBellButton));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    await _tapText(tester, 'قراءة الكل');
    Navigator.of(tester.element(find.byType(NotificationsScreen))).pop();
    await tester.pumpAndSettle();
    expect(tester.widget<HomeBellButton>(find.byType(HomeBellButton)).unread, isFalse);
  });

  testWidgets('tapping the favourite notice opens الخريطة with its station', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.notifications);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    await _tapText(tester, 'المكتبة فيها بونو تاني');
    expect(find.byType(MapTab), findsOneWidget);
    expect(tester.widget<HomeMap>(find.byType(HomeMap)).selected!.code, 'BUN-01');
  });

  testWidgets('debug: profile row opens the test screen; a button adds to the list', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.profile);
    expect(find.byType(ProfileScreen), findsOneWidget);
    await _tapText(tester, 'Test');
    expect(find.byType(TestNotificationsScreen), findsOneWidget);
    expect(find.text('Lock the phone or go to home screen to see the notification banner.'), findsOneWidget);
    await _tapText(tester, '4 · Power bank low');
    expect(NotificationStore.shared.items.first.kind, NoticeKind.powerBankLow);
    // The list builds lazily; Clear all sits below the Wallet section.
    await tester.scrollUntilVisible(find.text('Clear all'), 300, scrollable: find.byType(Scrollable).last);
    await _tapText(tester, 'Clear all');
    expect(NotificationStore.shared.items, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  test('time labels', () {
    final now = DateTime(2026, 11, 15, 14, 14);
    expect(noticeTimeLabel(now, now), 'دلوقتي');
    expect(noticeTimeLabel(now.subtract(const Duration(minutes: 12)), now), '12 د');
    expect(noticeTimeLabel(now.subtract(const Duration(hours: 2)), now), '2 س');
    expect(noticeTimeLabel(DateTime(2026, 11, 14, 20), now), 'أمس');
    expect(noticeTimeLabel(DateTime(2026, 11, 12, 18), now), 'الخميس');
  });

  test('scheduled reminder stays hidden until its time, and cancel drops it', () async {
    await NotificationService.shared.scheduleRentalReminder(after: const Duration(hours: 1));
    expect(NotificationStore.shared.items.where((n) => n.id == NotificationService.reminderId), isEmpty);
    expect(NotificationStore.shared.allIncludingScheduled.where((n) => n.id == NotificationService.reminderId),
        hasLength(1));
    await NotificationService.shared.cancelRentalReminder();
    expect(NotificationStore.shared.allIncludingScheduled.where((n) => n.id == NotificationService.reminderId),
        isEmpty);
  });
}
