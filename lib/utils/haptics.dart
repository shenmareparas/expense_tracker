import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Helper class to conditionally trigger haptic feedback based on user settings.
///
/// Decoupled from `ThemeViewModel` and `Provider`: `ThemeViewModel` keeps
/// [enabled] synchronized whenever the user preference loads or changes.
class AppHaptics {
  static bool enabled = true;

  static void selectionClick([BuildContext? context]) {
    if (enabled && (context == null || context.mounted)) {
      HapticFeedback.selectionClick();
    }
  }

  static void lightImpact([BuildContext? context]) {
    if (enabled && (context == null || context.mounted)) {
      HapticFeedback.lightImpact();
    }
  }

  static void mediumImpact([BuildContext? context]) {
    if (enabled && (context == null || context.mounted)) {
      HapticFeedback.mediumImpact();
    }
  }

  static void vibrate([BuildContext? context]) {
    if (enabled && (context == null || context.mounted)) {
      HapticFeedback.vibrate();
    }
  }
}
