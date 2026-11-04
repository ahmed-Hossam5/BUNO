import 'package:flutter/foundation.dart';

import 'phone_battery.dart';

/// In-memory app settings (/settings). Nothing is persisted yet.
class MockSettings {
  MockSettings._();

  static final hourReminder = ValueNotifier<bool>(true);
  static final lowBatteryAlert = ValueNotifier<bool>(true);

  /// In-app "تقليل الحركة": BunoLottieIcon rests on its last frame while
  /// this is true, on top of the platform's reduced-motion setting.
  static final reduceMotion = ValueNotifier<bool>(false);

  /// Debug-only "تجربة: من غير نت": the home scan button and /confirm's
  /// unlock open /offline instead.
  static final simulateOffline = ValueNotifier<bool>(false);

  /// Debug-only "تجربة: أسبوع الامتحانات": home leads with the next exam
  /// and the study-night pack (as on /exam).
  static final examMode = ValueNotifier<bool>(false);

  static void reset() {
    hourReminder.value = true;
    lowBatteryAlert.value = true;
    reduceMotion.value = false;
    simulateOffline.value = false;
    examMode.value = false;
    PhoneBattery.debugOverride.value = BatteryDebug.real;
  }
}

/// Mock user shown on /profile/edit.
class MockProfile {
  MockProfile._();

  static String name = '[اسم المستخدم]';
  static String phone = '+20 1X XXXX XXXX';
  static String email = 'name@[uni].edu.eg';
}

class BunoNotification {
  const BunoNotification({
    required this.lottie,
    required this.title,
    required this.body,
    required this.time,
    this.unread = false,
  });

  /// Animated icon in assets/lottie/.
  final String lottie;
  final String title;
  final String body;
  final String time;
  final bool unread;
}

const mockNotifications = [
  BunoNotification(lottie: 'clock', title: 'فاضل 10 دقايق', body: 'وتبدأ الساعة التانية', time: 'دلوقتي', unread: true),
  BunoNotification(lottie: 'success', title: 'رجع مكانه', body: 'الإيصال جاهز', time: '10:40', unread: true),
  BunoNotification(lottie: 'receipt', title: 'اتضاف [المبلغ]', body: 'فودافون كاش', time: 'امبارح'),
  BunoNotification(lottie: 'battery_low', title: 'موبايلك تحت 20%', body: 'فيه محطة على بعد [الوقت]', time: 'امبارح'),
  BunoNotification(lottie: 'heart', title: 'صاحبك اشترك بكودك', body: '30 دقيقة ببلاش ليك', time: 'السبت'),
];
