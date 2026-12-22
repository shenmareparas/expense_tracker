import 'package:material_ui/material_ui.dart';

/// Shared border-radius constants used across the app for visual consistency.
abstract final class AppRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double hero = 28;
  static const double pill = 999;

  static BorderRadius get smBorder => BorderRadius.circular(sm);
  static BorderRadius get mdBorder => BorderRadius.circular(md);
  static BorderRadius get lgBorder => BorderRadius.circular(lg);
  static BorderRadius get xlBorder => BorderRadius.circular(xl);
  static BorderRadius get heroBorder => BorderRadius.circular(hero);
  static BorderRadius get pillBorder => BorderRadius.circular(pill);
}

/// Shared spacing constants.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double fabClearance = 96;
}

/// Shared dialog sizing and padding tokens so every modal dialog renders at a
/// consistent width, corner radius, and action spacing across the app.
abstract final class AppDialogTokens {
  static const double maxWidth = 360;
  static const EdgeInsets insetPadding = EdgeInsets.symmetric(
    horizontal: 24,
    vertical: 24,
  );
  static const EdgeInsets contentPadding = EdgeInsets.fromLTRB(24, 12, 24, 20);
  static const EdgeInsets actionsPadding = EdgeInsets.fromLTRB(20, 4, 20, 20);
  static const BoxConstraints constraints = BoxConstraints(maxWidth: maxWidth);
}

/// Semantic color tokens exposed via [ThemeExtension] for light and dark modes.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  final Color income;
  final Color incomeContainer;
  final Color expense;
  final Color expenseContainer;
  final Color warning;
  final Color warningContainer;
  final Color upi;
  final Color upiContainer;
  final Color cash;
  final Color cashContainer;
  final Color cardBorder;
  final Color mutedText;

  const AppSemanticColors({
    required this.income,
    required this.incomeContainer,
    required this.expense,
    required this.expenseContainer,
    required this.warning,
    required this.warningContainer,
    required this.upi,
    required this.upiContainer,
    required this.cash,
    required this.cashContainer,
    required this.cardBorder,
    required this.mutedText,
  });

  static const AppSemanticColors light = AppSemanticColors(
    income: Color(0xFF059669),
    incomeContainer: Color(0xFFD1FAE5),
    expense: Color(0xFFDC2626),
    expenseContainer: Color(0xFFFEE2E2),
    warning: Color(0xFFD97706),
    warningContainer: Color(0xFFFEF3C7),
    upi: Color(0xFF2563EB),
    upiContainer: Color(0xFFDBEAFE),
    cash: Color(0xFFB45309),
    cashContainer: Color(0xFFFEF3C7),
    cardBorder: Color(0x14000000),
    mutedText: Color(0x99000000),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    income: Color(0xFF34D399),
    incomeContainer: Color(0xFF064E3B),
    expense: Color(0xFFF87171),
    expenseContainer: Color(0xFF450A0A),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF451A03),
    upi: Color(0xFF60A5FA),
    upiContainer: Color(0xFF172554),
    cash: Color(0xFFFCD34D),
    cashContainer: Color(0xFF422006),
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
    Color? incomeContainer,
    Color? expense,
    Color? expenseContainer,
    Color? warning,
    Color? warningContainer,
    Color? upi,
    Color? upiContainer,
    Color? cash,
    Color? cashContainer,
    Color? cardBorder,
    Color? mutedText,
  }) {
    return AppSemanticColors(
      income: income ?? this.income,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expense: expense ?? this.expense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      upi: upi ?? this.upi,
      upiContainer: upiContainer ?? this.upiContainer,
      cash: cash ?? this.cash,
      cashContainer: cashContainer ?? this.cashContainer,
      cardBorder: cardBorder ?? this.cardBorder,
      mutedText: mutedText ?? this.mutedText,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      income: Color.lerp(income, other.income, t) ?? income,
      incomeContainer:
          Color.lerp(incomeContainer, other.incomeContainer, t) ??
          incomeContainer,
      expense: Color.lerp(expense, other.expense, t) ?? expense,
      expenseContainer:
          Color.lerp(expenseContainer, other.expenseContainer, t) ??
          expenseContainer,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t) ??
          warningContainer,
      upi: Color.lerp(upi, other.upi, t) ?? upi,
      upiContainer:
          Color.lerp(upiContainer, other.upiContainer, t) ?? upiContainer,
      cash: Color.lerp(cash, other.cash, t) ?? cash,
      cashContainer:
          Color.lerp(cashContainer, other.cashContainer, t) ?? cashContainer,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t) ?? cardBorder,
      mutedText: Color.lerp(mutedText, other.mutedText, t) ?? mutedText,
    );
  }
}

/// Subtle tonal wash gradient harmonizing with the app's flat M3 surfaces.
LinearGradient appHeroGradient(BuildContext context, {Color? accentColor}) {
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
    gradient: appHeroGradient(context, accentColor: accent),
    borderRadius: borderRadius ?? AppRadii.xlBorder,
    border: Border.all(
      color: accent.withValues(alpha: isDark ? 0.22 : 0.16),
      width: 1,
    ),
  );
}
