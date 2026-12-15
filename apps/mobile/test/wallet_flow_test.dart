import 'dart:convert';

import 'package:buno/app_routes.dart';
import 'package:buno/data/mock_rental.dart';
import 'package:buno/data/mock_topup.dart';
import 'package:buno/data/mock_wallet.dart';
import 'package:buno/data/notification_store.dart';
import 'package:buno/main.dart';
import 'package:buno/screens/map/map_tab.dart';
import 'package:buno/screens/station/confirm_screen.dart' show LowBalanceSheet;
import 'package:buno/screens/topup/topup_declined_screen.dart';
import 'package:buno/screens/topup/topup_done_screen.dart';
import 'package:buno/screens/topup/topup_pending_screen.dart';
import 'package:buno/screens/topup/topup_screen.dart';
import 'package:buno/screens/topup/transfer_screen.dart';
import 'package:buno/screens/wallet/topup_receipt_screen.dart';
import 'package:buno/screens/wallet/trip_receipt_screen.dart';
import 'package:buno/screens/wallet/wallet_history_screen.dart';
import 'package:buno/screens/wallet/wallet_parts.dart';
import 'package:buno/screens/wallet/wallet_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'home_screen_test.dart' show loadBunoFonts;
import 'reduced_motion.dart';

Future<void> _pumpRoute(
  WidgetTester tester,
  Size size,
  String route, [
  Object? args,
]) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(BunoApp(key: UniqueKey()));
  await tester.pumpAndSettle();
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .pushNamed(route, arguments: args);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The screen's main (green or grey) button.
WalletButton _button(WidgetTester tester) =>
    tester.widget<WalletButton>(find.byType(WalletButton).first);

Future<void> _tapButton(WidgetTester tester) async {
  await tester.tap(find.byType(WalletButton).first);
  await tester.pumpAndSettle();
}

// A 1x1 transparent PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  test(
    'pending finds newest pending even when a newer top-up was approved',
    () {
      final session = RentalSession();
      final older = WalletTopup(
        id: 'older',
        amount: 100,
        method: TopupMethod.vodafoneCash,
        sentAt: DateTime(2026, 11, 9),
      );
      final newer = WalletTopup(
        id: 'newer',
        amount: 200,
        method: TopupMethod.instaPay,
        sentAt: DateTime(2026, 11, 10),
        status: TopupStatus.done,
      );
      final store = WalletStore(session: session, topups: [older, newer]);
      expect(store.pending, same(older));
      store.dispose();
      expect(() => session.setBalance(1), returnsNormally);
      session.dispose();
    },
  );

  test(
    'submit validates receipt and amount and blocks simultaneous requests',
    () async {
      final session = RentalSession();
      final store = WalletStore(session: session);
      addTearDown(store.dispose);
      addTearDown(session.dispose);
      const valid = TopupRequest(amount: 100, method: TopupMethod.vodafoneCash);
      await expectLater(store.submit(valid), throwsArgumentError);
      await expectLater(
        store.submit(
          const TopupRequest(amount: 0, method: TopupMethod.vodafoneCash),
          receipt: Uint8List.fromList([1]),
        ),
        throwsArgumentError,
      );
      final first = store.submit(valid, receipt: Uint8List.fromList([1]));
      expect(store.isSubmitting, isTrue);
      await expectLater(
        store.submit(valid, receipt: Uint8List.fromList([2])),
        throwsStateError,
      );
      await first;
      expect(store.isSubmitting, isFalse);
      expect(store.topups, hasLength(1));
    },
  );
  setUpAll(loadBunoFonts);
  setUp(useFakeBattery);
  setUp(useReducedMotion);
  setUp(useFakeScanCamera);

  late double balance;
  late List<FinishedTrip> trips;
  setUp(() {
    balance = rentalSession.balance;
    trips = rentalSession.history;
  });
  tearDown(() {
    rentalSession.setBalance(balance);
    rentalSession.debugSetHistory(trips);
    walletStore.debugReset();
    NotificationStore.shared.clear();
  });

  // Same phone sizes as home_screen_test.dart.
  const sizes = [
    Size(390, 844),
    Size(375, 667),
    Size(360, 640),
    Size(320, 568),
    Size(430, 932),
    Size(412, 915),
  ];

  final screens = <String, (Type, Object? Function())>{
    AppRoutes.wallet: (WalletScreen, () => null),
    AppRoutes.topup: (TopupScreen, () => null),
    AppRoutes.topupTransfer: (TransferScreen, () => null),
    AppRoutes.topupPending: (TopupPendingScreen, () => walletStore.pending!.id),
    AppRoutes.topupDone: (TopupDoneScreen, () => 'TX-20469'),
    AppRoutes.topupDeclined: (TopupDeclinedScreen, () => 'TX-20455'),
    AppRoutes.walletHistory: (WalletHistoryScreen, () => null),
    AppRoutes.walletTrip: (TripReceiptScreen, () => null),
    AppRoutes.walletTopup: (TopupReceiptScreen, () => 'TX-20469'),
  };

  for (final size in sizes) {
    final at = '${size.width.toInt()}x${size.height.toInt()}';
    for (final MapEntry(key: route, value: (type, args)) in screens.entries) {
      testWidgets('$route: no overflow and RTL at $at', (tester) async {
        await _pumpRoute(tester, size, route, args());
        expect(tester.takeException(), isNull);
        expect(find.byType(type), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(type))),
          TextDirection.rtl,
        );
      });
    }

    testWidgets('empty wallet (W9): no overflow at $at', (tester) async {
      walletStore.debugEmpty();
      await _pumpRoute(tester, size, AppRoutes.wallet);
      expect(tester.takeException(), isNull);
      expect(find.text('لسه مفيش عمليات'), findsOneWidget);
    });

    testWidgets('insufficient-balance sheet (W10): no overflow at $at', (
      tester,
    ) async {
      walletStore.debugBelowMinimum();
      await _pumpRoute(tester, size, AppRoutes.map);
      await tester.tap(find.text('امسح'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LowBalanceSheet), findsOneWidget);
    });
  }

  testWidgets('W1: pending banner, last 3 rows, السجل opens history', (
    tester,
  ) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.wallet);
    expect(
      find.textContaining('جنيه بيتراجع', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(WalletItemRow), findsNWidgets(WalletScreen.recentCount));

    await _tapText(tester, 'السجل');
    expect(find.byType(WalletHistoryScreen), findsOneWidget);
  });

  testWidgets('W1: no banner when the newest top-up is not pending', (
    tester,
  ) async {
    walletStore.approve(walletStore.pending!.id);
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.wallet);
    expect(find.textContaining('بيتراجع', findRichText: true), findsNothing);
  });

  testWidgets('W7: chips filter rentals and top-ups', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.walletHistory);
    int rows<T extends WalletItem>() => tester
        .widgetList<WalletItemRow>(
          find.byType(WalletItemRow, skipOffstage: false),
        )
        .where((r) => r.item is T)
        .length;
    expect(rows<WalletRental>(), greaterThan(0));
    expect(rows<WalletTopupItem>(), greaterThan(0));

    await _tapText(tester, 'إيجار');
    expect(rows<WalletTopupItem>(), 0);
    await _tapText(tester, 'شحن');
    expect(rows<WalletRental>(), 0);
  });

  testWidgets('W2: method swaps the steps; نسخ copies', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await _pumpRoute(tester, const Size(390, 844), AppRoutes.topup);
    expect(find.text('ارفع صورة الإيصال'), findsOneWidget);
    await _tapText(tester, 'نسخ');
    expect(copied, TopupMethod.vodafoneCash.account);
    expect(find.text('اتنسخ'), findsOneWidget);

    await _tapText(tester, 'إنستا باي');
    expect(find.text('ارفع سكرين شوت من التحويل'), findsOneWidget);
    await _tapText(tester, '200');
    // Let the "اتنسخ" snackbar leave the button.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await _tapButton(tester);
    final transfer = tester.widget<TransferScreen>(find.byType(TransferScreen));
    expect(transfer.request.amount, 200);
    expect(transfer.request.method, TopupMethod.instaPay);
  });

  testWidgets(
    'W3 → W4: send stays grey until a photo, then creates a pending top-up',
    (tester) async {
      const request = TopupRequest(
        amount: 200,
        method: TopupMethod.vodafoneCash,
      );
      ImageSource? asked;
      await _pumpRoute(tester, const Size(390, 844), AppRoutes.wallet);
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: AppRoutes.topupTransfer),
              builder: (_) => TransferScreen(
                request: request,
                pickReceipt: (source) async {
                  asked = source;
                  return XFile.fromData(
                    _png,
                    name: 'receipt_1931.png',
                    path: '/photos/receipt_1931.png',
                    mimeType: 'image/png',
                  );
                },
              ),
            ),
          );
      await tester.pumpAndSettle();
      expect(_button(tester).onPressed, isNull);

      await _tapText(tester, 'ارفع صورة الإيصال');
      await _tapText(tester, 'من الصور');
      expect(asked, ImageSource.gallery);
      expect(find.text('الصورة جاهزة'), findsOneWidget);
      expect(find.text('receipt_1931.png'), findsOneWidget);
      expect(_button(tester).onPressed, isNotNull);

      final before = walletStore.topups.length;
      await _tapButton(tester);
      expect(find.byType(TopupPendingScreen), findsOneWidget);
      expect(walletStore.topups.length, before + 1);
      expect(walletStore.pending!.amount, 200);

      await _tapText(tester, 'تمام');
      expect(find.byType(WalletScreen), findsOneWidget);
    },
  );

  testWidgets('receipt picker failure shows retryable message', (tester) async {
    var attempts = 0;
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.wallet);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => TransferScreen(
              request: const TopupRequest(
                amount: 100,
                method: TopupMethod.vodafoneCash,
              ),
              pickReceipt: (_) async {
                attempts++;
                if (attempts == 1) throw StateError('picker unavailable');
                return XFile.fromData(
                  _png,
                  name: 'receipt.png',
                  mimeType: 'image/png',
                );
              },
            ),
          ),
        );
    await tester.pumpAndSettle();
    await _tapText(tester, 'ارفع صورة الإيصال');
    await _tapText(tester, 'من الصور');
    expect(find.text('الصورة متفتحتش. جرّب تاني.'), findsOneWidget);
    await _tapText(tester, 'ارفع صورة الإيصال');
    await _tapText(tester, 'من الصور');
    expect(attempts, 2);
    expect(find.text('الصورة جاهزة'), findsOneWidget);
  });

  testWidgets(
    'W4 → W5: approving adds the amount and notifies; خد بونو opens the map',
    (tester) async {
      final id = walletStore.pending!.id;
      await _pumpRoute(
        tester,
        const Size(390, 844),
        AppRoutes.topupPending,
        id,
      );
      final before = rentalSession.balance;

      walletStore.approve(id);
      await tester.pumpAndSettle();
      expect(find.byType(TopupDoneScreen), findsOneWidget);
      expect(rentalSession.balance, before + 100);
      expect(
        NotificationStore.shared.items.first.kind,
        NoticeKind.walletTopupDone,
      );

      await _tapButton(tester);
      expect(find.byType(MapTab), findsOneWidget);
    },
  );

  testWidgets(
    'W4 → W6: declining keeps the balance; ارفع إيصال تاني keeps amount and method',
    (tester) async {
      final id = walletStore.pending!.id;
      await _pumpRoute(
        tester,
        const Size(390, 844),
        AppRoutes.topupPending,
        id,
      );
      final before = rentalSession.balance;

      walletStore.decline(id);
      await tester.pumpAndSettle();
      expect(find.byType(TopupDeclinedScreen), findsOneWidget);
      expect(find.text('الإيصال مش واضح'), findsOneWidget);
      expect(rentalSession.balance, before);
      expect(
        NotificationStore.shared.items.first.kind,
        NoticeKind.walletTopupDeclined,
      );

      await _tapButton(tester);
      final transfer = tester.widget<TransferScreen>(
        find.byType(TransferScreen),
      );
      expect(transfer.request.amount, 100);
      expect(transfer.request.method, TopupMethod.vodafoneCash);
    },
  );

  testWidgets('W6 shows the reason from data', (tester) async {
    await _pumpRoute(
      tester,
      const Size(390, 844),
      AppRoutes.topupDeclined,
      'TX-20455',
    );
    expect(find.text('المبلغ اللي في الإيصال مش مطابق'), findsOneWidget);
  });

  testWidgets('W11: عرض opens the receipt viewer', (tester) async {
    await _pumpRoute(
      tester,
      const Size(390, 844),
      AppRoutes.walletTopup,
      'TX-20469',
    );
    await _tapText(tester, 'عرض');
    expect(find.byType(ReceiptViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'W10: below minimum, scan shows the sheet; اشحن دلوقتي opens /topup, مش دلوقتي closes',
    (tester) async {
      walletStore.debugBelowMinimum();
      await _pumpRoute(tester, const Size(390, 844), AppRoutes.wallet);
      await tester.tap(find.text('امسح'));
      await tester.pumpAndSettle();
      expect(find.text('رصيدك مش كفاية'), findsOneWidget);

      await _tapText(tester, 'مش دلوقتي');
      expect(find.byType(LowBalanceSheet), findsNothing);

      await tester.tap(find.text('امسح'));
      await tester.pumpAndSettle();
      await _tapText(tester, 'اشحن دلوقتي');
      expect(find.byType(TopupScreen), findsOneWidget);
    },
  );

  testWidgets('notification tap on a declined top-up opens W6', (tester) async {
    await _pumpRoute(tester, const Size(390, 844), AppRoutes.notifications);
    walletStore.decline(walletStore.pending!.id);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الشحن متقبلش').first);
    await tester.pumpAndSettle();
    expect(find.byType(TopupDeclinedScreen), findsOneWidget);
  });
}
