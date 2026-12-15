import 'package:buno/app_routes.dart';
import 'package:buno/l10n/buno_locale.dart';
import 'package:buno/main.dart';
import 'package:buno/widgets/buno_back_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_battery.dart';
import 'fake_scan_camera.dart';
import 'reduced_motion.dart';

void main() {
  setUp(useFakeBattery);
  setUp(useFakeScanCamera);
  setUp(useReducedMotion);

  for (final locale in [BunoLocale.arabic, BunoLocale.english]) {
    for (final route in [
      AppRoutes.station,
      AppRoutes.topup,
      AppRoutes.settings,
    ]) {
      testWidgets(
        'back button is at start on $route in ${locale.languageCode}',
        (tester) async {
          BunoLocale.current.value = locale;
          addTearDown(BunoLocale.reset);
          tester.view.physicalSize = const Size(1170, 2532);
          tester.view.devicePixelRatio = 3;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(BunoApp(initialRoute: route));
          await tester.pumpAndSettle();

          final button = tester.getRect(find.byType(BunoBackButton).first);
          final screen = tester.getSize(find.byType(MaterialApp));
          if (locale == BunoLocale.arabic) {
            expect(button.center.dx, greaterThan(screen.width / 2));
          } else {
            expect(button.center.dx, lessThan(screen.width / 2));
          }
        },
      );
    }
  }
}
