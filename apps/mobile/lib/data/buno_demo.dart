import 'package:flutter/foundation.dart';

/// Enables hardware and state simulations during a local demo.
abstract final class BunoDemo {
  static final showControls = ValueNotifier<bool>(!kReleaseMode);
}
