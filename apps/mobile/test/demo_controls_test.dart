import 'package:buno/app_routes.dart';
import 'package:buno/data/buno_demo.dart';
import 'package:buno/l10n/buno_locale.dart';
import 'package:buno/main.dart';
import 'package:buno/widgets/buno_demo_chip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'reduced_motion.dart';

void main() {
  setUp(() {
    BunoLocale.reset();
    BunoDemo.showControls.value = false;
    useFakeBattery();
    useFakeScanCamera();
    useReducedMotion();
  });
  tearDown(() => BunoDemo.showControls.value = true);

  testWidgets('one switch hides simulation controls on their screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final route in [
      AppRoutes.settings,
      AppRoutes.scan,
      AppRoutes.scanNfc,
      AppRoutes.unlocking,
      AppRoutes.rental,
      AppRoutes.returnUnit,
    ]) {
      await tester.pumpWidget(BunoApp(key: UniqueKey(), initialRoute: route));
      await tester.pumpAndSettle();
      expect(find.byType(BunoDemoChip), findsNothing, reason: route);
    }
  });

  testWidgets('seven version taps reveal the demo controls', (tester) async {
    await tester.pumpWidget(const BunoApp(initialRoute: AppRoutes.settings));
    await tester.pumpAndSettle();
    final version = find.text('الإصدار 0.1.0');
    await tester.scrollUntilVisible(version, 200);
    for (var i = 0; i < 6; i++) {
      await tester.tap(version);
      await tester.pump();
      expect(BunoDemo.showControls.value, isFalse);
    }
    await tester.tap(version);
    await tester.pumpAndSettle();
    expect(BunoDemo.showControls.value, isTrue);
    expect(find.byType(BunoDemoChip), findsWidgets);
  });
}
