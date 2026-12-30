import 'package:intl/intl.dart';

import 'privacy_mode.dart';

/// Pure Dart currency formatting helper using Indian numbering (`en_IN`).
abstract final class CurrencyFormatter {
  static const masked = '₹ ••••••';
  static final NumberFormat _inDecimals = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _inWhole = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 0,
  );

  /// Formats [amount] with Indian comma grouping (e.g. `₹1,25,000.00`).
  ///
  /// When [trimZeroDecimals] is true, exact whole numbers omit `.00` (`₹250`).
  static String format(
    double amount, {
    bool showSign = false,
    bool trimZeroDecimals = false,
  }) {
    if (PrivacyMode.enabled) return masked;
    final absAmount = amount.abs();
    final isWhole = (absAmount - absAmount.roundToDouble()).abs() < 0.005;
    final formatted = (trimZeroDecimals && isWhole)
        ? _inWhole.format(absAmount)
        : _inDecimals.format(absAmount);

    if (amount < 0) return '-$formatted';
    if (showSign && amount > 0) return '+$formatted';
    return formatted;
  }

  /// Formats an amount with an explicit `+` or `-` prefix based on [isIncome].
  static String formatSigned(
    double amount, {
    required bool isIncome,
    bool trimZeroDecimals = false,
  }) {
    if (PrivacyMode.enabled) return masked;
    final absFormatted = format(
      amount.abs(),
      trimZeroDecimals: trimZeroDecimals,
    );
    return '${isIncome ? '+' : '-'}$absFormatted';
  }

  /// Formats [amount] compactly using Indian units (`k`, `L`, `Cr`).
  static String formatCompact(double amount, {bool includeSymbol = true}) {
    if (PrivacyMode.enabled) return includeSymbol ? masked : '••••••';
    final sign = amount < 0 ? '-' : '';
    final absVal = amount.abs();
    final symbol = includeSymbol ? '₹' : '';

    if (absVal >= 10000000) {
      final v = absVal / 10000000;
      return '$sign$symbol${_trimTrailingZero(v)}Cr';
    }
    if (absVal >= 100000) {
      final v = absVal / 100000;
      return '$sign$symbol${_trimTrailingZero(v)}L';
    }
    if (absVal >= 1000) {
      final v = absVal / 1000;
      return '$sign$symbol${_trimTrailingZero(v)}k';
    }
    if (absVal == 0) {
      return '${symbol}0';
    }
    return '$sign$symbol${absVal.round()}';
  }

  static String _trimTrailingZero(double value) {
    final s = value.toStringAsFixed(1);
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// Computes a clean, "nice" rounded Y-axis step interval so chart tick labels
  /// never collide or repeat after compact formatting.
  static double computeNiceInterval(double range, {int targetTicks = 4}) {
    if (range <= 0 || targetTicks <= 0) return 100;
    final rawStep = range / targetTicks;

    // Magnitude power of 10
    double mag = 1;
    while (rawStep / mag >= 10) {
      mag *= 10;
    }
    while (rawStep / mag < 1) {
      mag /= 10;
    }

    final normalized = rawStep / mag;
    double niceNormalized;
    if (normalized <= 1) {
      niceNormalized = 1;
    } else if (normalized <= 2) {
      niceNormalized = 2;
    } else if (normalized <= 2.5) {
      niceNormalized = 2.5;
    } else if (normalized <= 5) {
      niceNormalized = 5;
    } else {
      niceNormalized = 10;
    }
    return niceNormalized * mag;
  }
}
