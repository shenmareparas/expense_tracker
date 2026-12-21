import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Shared expressive gradient hero card used on Home, Split, and Analytics.
class SummaryHeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const SummaryHeroCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final container = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: appHeroGradient(context),
        borderRadius: AppRadii.heroBorder,
        border: isDark
            ? Border.all(color: primary.withValues(alpha: 0.28), width: 1.2)
            : null,
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: isDark ? 0.14 : 0.24),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );

    if (onTap == null) return container;
    return Material(
      color: Colors.transparent,
      borderRadius: AppRadii.heroBorder,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadii.heroBorder,
        child: container,
      ),
    );
  }
}
