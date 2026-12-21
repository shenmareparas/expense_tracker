import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../widgets/summary_hero_card.dart';

/// Compact flat M3 tonal cashflow summary card displayed at the top of Transactions.
class HomeSummaryCard extends StatelessWidget {
  final double income;
  final double expense;
  final int transactionCount;
  final String periodLabel;
  final double pendingSplitOwedToUser;
  final double pendingSplitUserOwes;
  final VoidCallback? onOpenSplitTab;

  const HomeSummaryCard({
    super.key,
    required this.income,
    required this.expense,
    required this.transactionCount,
    required this.periodLabel,
    this.pendingSplitOwedToUser = 0,
    this.pendingSplitUserOwes = 0,
    this.onOpenSplitTab,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final net = income - expense;
    final hasVolume = income > 0 || expense > 0;
    final isSurplus = net > 0.005;
    final isDeficit = net < -0.005;
    final accentColor = isSurplus
        ? semantics.income
        : isDeficit
        ? semantics.expense
        : theme.colorScheme.primary;

    final splitNet = pendingSplitOwedToUser - pendingSplitUserOwes;
    final hasPendingSplits =
        pendingSplitOwedToUser > 0.01 || pendingSplitUserOwes > 0.01;
    final splitColor = splitNet >= 0 ? semantics.income : semantics.warning;

    return SummaryHeroCard(
      padding: const EdgeInsets.all(18),
      accentColor: theme.colorScheme.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: period label + entry count pill
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  periodLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              HeroStatusPill(
                label:
                    '$transactionCount ${transactionCount == 1 ? 'entry' : 'entries'}',
                color: hasVolume ? accentColor : theme.colorScheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Rolling net cashflow figure
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: net),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return Text(
                CurrencyFormatter.format(value, showSign: value > 0),
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: hasVolume
                      ? (isSurplus
                            ? semantics.income
                            : isDeficit
                            ? semantics.expense
                            : theme.colorScheme.onSurface)
                      : theme.colorScheme.onSurface,
                  letterSpacing: -0.8,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
            },
          ),

          if (hasVolume) ...[
            const SizedBox(height: 12),
            HeroRatioBar(
              leftValue: income,
              rightValue: expense,
              height: 5,
            ),
          ],
          const SizedBox(height: 14),

          // Income & Spent metric tiles (shared geometry with Split card)
          Row(
            children: [
              Expanded(
                child: HeroMetricTile(
                  label: 'Income',
                  amount: income,
                  icon: Icons.arrow_downward_rounded,
                  accentColor: semantics.income,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HeroMetricTile(
                  label: 'Spent',
                  amount: expense,
                  icon: Icons.arrow_upward_rounded,
                  accentColor: semantics.expense,
                ),
              ),
            ],
          ),

          if (hasPendingSplits && onOpenSplitTab != null) ...[
            const SizedBox(height: 12),
            Material(
              color: splitColor.withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: AppRadii.smBorder,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onOpenSplitTab,
                borderRadius: AppRadii.smBorder,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: AppRadii.smBorder,
                    border: Border.all(
                      color: splitColor.withValues(alpha: isDark ? 0.24 : 0.18),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.call_split_rounded,
                        size: 15,
                        color: splitColor,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          splitNet >= 0
                              ? 'Splits: friends owe you ${CurrencyFormatter.format(splitNet.abs(), trimZeroDecimals: true)}'
                              : 'Splits: you owe ${CurrencyFormatter.format(splitNet.abs(), trimZeroDecimals: true)}',
                          style: TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 17,
                        color: splitColor,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
