import 'package:flutter/foundation.dart';

import 'mock_rental.dart';

/// Debug overrides shared by the الرئيسية and الخريطة tabs (logo
/// long-press, 🧪 Test → Home states). Memory only.
abstract final class HomeDebug {
  /// Forces renting (true) or taking (false); null follows the rental.
  static final renting = ValueNotifier<bool?>(null);

  /// When the forced rental "started", for its timer.
  static DateTime? start;

  static void setRenting(bool? on) {
    start = on == true ? DateTime.now() : null;
    renting.value = on;
  }

  static void reset() => setRenting(null);

  /// Renting, real or forced.
  static bool get isRenting => renting.value ?? rentalSession.state == RentalState.active;

  /// Time on the rental, real or forced.
  static Duration get elapsed {
    if (renting.value == null && rentalSession.state == RentalState.active) return rentalSession.elapsed;
    final s = start;
    return s == null ? Duration.zero : DateTime.now().difference(s);
  }
}
