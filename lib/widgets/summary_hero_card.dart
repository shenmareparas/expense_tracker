import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/currency_formatter.dart';

/// Shared flat M3 tonal hero card container matching the rest of the app.
///
/// Uses a subtle accent wash, hairline border, and smooth animated transitions
/// instead of opaque dark/indigo gradient slabs or heavy glowing shadows.
class SummaryHeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accentColor;
  final BorderRadius? borderRadius;
  final VoidCallback? onTap;

  const SummaryHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.accentColor,
    this.borderRadius,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final radius = borderRadius ?? AppRadii.xlBorder;

    final container = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: padding,
      decoration: appHeroSurfaceDecoration(
        context,
        accentColor: accentColor,
        borderRadius: radius,
      ),
      child: child,
    );

    if (onTap == null) return container;
    return Material(
      color: Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, borderRadius: radius, child: container),
    );
  }
}

/// Compact tonal status badge pill used inside hero summary cards.
class HeroStatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const HeroStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.11),
        borderRadius: AppRadii.pillBorder,
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.28 : 0.20),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Recessed tonal sub-card metric tile shared by Home Cashflow & Split cards.
class HeroMetricTile extends StatelessWidget {
  final String label;
  final double amount;
  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final VoidCallback? onTap;

  const HeroMetricTile({
    super.key,
    required this.label,
    required this.amount,
    required this.icon,
    required this.accentColor,
    this.isSelected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final bgColor = isSelected
        ? accentColor.withValues(alpha: isDark ? 0.16 : 0.10)
        : (isDark
              ? Colors.white.withValues(alpha: 0.04)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.42,
                ));

    final borderColor = isSelected
        ? accentColor.withValues(alpha: isDark ? 0.65 : 0.55)
        : semantics.cardBorder;

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: AppRadii.mdBorder,
        border: Border.all(color: borderColor, width: isSelected ? 1.4 : 1),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.20 : 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 14, color: accentColor),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  CurrencyFormatter.format(amount, trimZeroDecimals: true),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadii.mdBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.mdBorder,
        child: content,
      ),
    );
  }
}

/// Clean dual-segment proportion bar for Income/Spent or Owed/Owes comparisons.
class HeroRatioBar extends StatelessWidget {
  final double leftValue;
  final double rightValue;
  final Color? leftColor;
  final Color? rightColor;
  final double height;

  const HeroRatioBar({
    super.key,
    required this.leftValue,
    required this.rightValue,
    this.leftColor,
    this.rightColor,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final total = leftValue + rightValue;
    if (total <= 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ratio = (leftValue / total).clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: AppRadii.pillBorder,
      child: Container(
        height: height,
        width: double.infinity,
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : theme.colorScheme.outline.withValues(alpha: 0.12),
        child: Row(
          children: [
            if (leftValue > 0)
              Expanded(
                flex: (ratio * 100).round().clamp(1, 99),
                child: Container(color: leftColor ?? semantics.income),
              ),
            if (leftValue > 0 && rightValue > 0) const SizedBox(width: 2),
            if (rightValue > 0)
              Expanded(
                flex: ((1.0 - ratio) * 100).round().clamp(1, 99),
                child: Container(color: rightColor ?? semantics.expense),
              ),
          ],
        ),
      ),
    );
  }
}
