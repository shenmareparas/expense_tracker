import 'package:material_ui/material_ui.dart';

/// Shared border-radius constants used across the app for visual consistency.
abstract final class AppRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double hero = 28;
  static const double pill = 999;

  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgBorder = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlBorder = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius heroBorder = BorderRadius.all(
    Radius.circular(hero),
  );
  static const BorderRadius pillBorder = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// Shared spacing constants.
abstract final class AppSpacing {
  static const double fabClearance = 96;
}

/// Shared dialog sizing and padding tokens so every modal dialog renders at a
/// consistent width, corner radius, and action spacing across the app.
abstract final class AppDialogTokens {
  static const double _maxWidth = 360;
  static const EdgeInsets insetPadding = EdgeInsets.symmetric(
    horizontal: 24,
    vertical: 24,
  );
  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(24, 12, 24, 20);
  static const EdgeInsets actionsPadding = EdgeInsets.fromLTRB(20, 4, 20, 20);
  static const BoxConstraints constraints = BoxConstraints(maxWidth: _maxWidth);
}

/// Semantic color tokens exposed via [ThemeExtension] for light and dark modes.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  final Color income;
  final Color expense;
  final Color warning;
  final Color upi;
  final Color cash;
  final Color cardBorder;
  final Color mutedText;

  const AppSemanticColors({
    required this.income,
    required this.expense,
    required this.warning,
    required this.upi,
    required this.cash,
    required this.cardBorder,
    required this.mutedText,
  });

  static const AppSemanticColors light = AppSemanticColors(
    income: Color(0xFF059669),
    expense: Color(0xFFDC2626),
    warning: Color(0xFFD97706),
    upi: Color(0xFF2563EB),
    cash: Color(0xFFB45309),
    cardBorder: Color(0x14000000),
    mutedText: Color(0x99000000),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    income: Color(0xFF34D399),
    expense: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    upi: Color(0xFF60A5FA),
    cash: Color(0xFFFCD34D),
    cardBorder: Color(0x14FFFFFF),
    mutedText: Color(0x99FFFFFF),
  );

  static AppSemanticColors of(BuildContext context) {
    final ext = Theme.of(context).extension<AppSemanticColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  AppSemanticColors copyWith({
    Color? income,
    Color? expense,
    Color? warning,
    Color? upi,
    Color? cash,
    Color? cardBorder,
    Color? mutedText,
  }) {
    return AppSemanticColors(
      income: income ?? this.income,
      expense: expense ?? this.expense,
      warning: warning ?? this.warning,
      upi: upi ?? this.upi,
      cash: cash ?? this.cash,
      cardBorder: cardBorder ?? this.cardBorder,
      mutedText: mutedText ?? this.mutedText,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      income: Color.lerp(income, other.income, t) ?? income,
      expense: Color.lerp(expense, other.expense, t) ?? expense,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      upi: Color.lerp(upi, other.upi, t) ?? upi,
      cash: Color.lerp(cash, other.cash, t) ?? cash,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
    );
  }
}

/// Subtle tonal wash gradient harmonizing with the app's flat M3 surfaces.
LinearGradient _appHeroGradient(BuildContext context, {Color? accentColor}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accent = accentColor ?? theme.colorScheme.primary;
  final baseSurface = isDark
      ? const Color(0xFF0A0A0A)
      : theme.colorScheme.surface;

  return LinearGradient(
    colors: [
      Color.alphaBlend(
        accent.withValues(alpha: isDark ? 0.10 : 0.07),
        baseSurface,
      ),
      Color.alphaBlend(
        accent.withValues(alpha: isDark ? 0.025 : 0.015),
        baseSurface,
      ),
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Flat M3 tonal card decoration used for primary summary hero cards.
BoxDecoration appHeroSurfaceDecoration(
  BuildContext context, {
  Color? accentColor,
  BorderRadius? borderRadius,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accent = accentColor ?? theme.colorScheme.primary;

  return BoxDecoration(
    gradient: _appHeroGradient(context, accentColor: accent),
    borderRadius: borderRadius ?? AppRadii.xlBorder,
    border: Border.all(
      color: accent.withValues(alpha: isDark ? 0.22 : 0.16),
      width: 1,
    ),
  );
}
