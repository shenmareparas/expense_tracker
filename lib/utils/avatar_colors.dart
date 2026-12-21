import 'package:material_ui/material_ui.dart';

/// Deterministic M3-harmonized avatar background and foreground color pairs.
@immutable
class AvatarColorPair {
  final Color background;
  final Color foreground;

  const AvatarColorPair(this.background, this.foreground);
}

abstract final class AvatarColors {
  static const List<Color> _seeds = [
    Color(0xFF6366F1), // Indigo
    Color(0xFF0EA5E9), // Sky
    Color(0xFF10B981), // Emerald
    Color(0xFFF59E0B), // Amber
    Color(0xFFEC4899), // Pink
    Color(0xFF8B5CF6), // Violet
    Color(0xFF14B8A6), // Teal
    Color(0xFFF97316), // Orange
    Color(0xFFEF4444), // Red
    Color(0xFF06B6D4), // Cyan
  ];

  /// Returns a stable accent color derived from [key] (user id or name).
  static Color seedFor(String key) {
    if (key.isEmpty) return _seeds.first;
    int hash = 0;
    for (int i = 0; i < key.length; i++) {
      hash = 0x1fffffff & (hash + key.codeUnitAt(i));
      hash = 0x1fffffff & (hash + ((0x0007ffff & hash) << 10));
      hash ^= hash >> 6;
    }
    hash = 0x1fffffff & (hash + ((0x03ffffff & hash) << 3));
    hash ^= hash >> 11;
    hash = 0x1fffffff & (hash + ((0x00003fff & hash) << 15));
    return _seeds[hash.abs() % _seeds.length];
  }

  static AvatarColorPair forKey(String key, {required bool isDark}) {
    final seed = seedFor(key);
    return AvatarColorPair(
      seed.withValues(alpha: isDark ? 0.24 : 0.14),
      isDark ? Color.lerp(seed, Colors.white, 0.35)! : seed,
    );
  }
}
