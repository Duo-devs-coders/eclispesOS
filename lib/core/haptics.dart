import 'package:flutter/services.dart';
import 'prefs.dart';

class Haptic {
  static void tap() {
    if (Prefs.i.haptics) HapticFeedback.selectionClick();
  }

  static void light() {
    if (Prefs.i.haptics) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (Prefs.i.haptics) HapticFeedback.mediumImpact();
  }
}
