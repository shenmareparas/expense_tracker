import 'package:material_ui/material_ui.dart';

import '../../../utils/currency_formatter.dart';
import '../../../widgets/summary_hero_card.dart';

/// Compact cashflow summary hero card displayed at the top of the Transactions tab.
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
    final net = income - expense;
    final splitNet = pendingSplitOwedToUser - pendingSplitUserOwes;
    final hasPendingSplits =
        pendingSplitOwedToUser > 0.01 || pendingSplitUserOwes > 0.01;

    return SummaryHeroCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    periodLabel,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '$transactionCount ${transactionCount == 1 ? 'entry' : 'entries'}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: net),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              return Text(
                CurrencyFormatter.format(value, showSign: value > 0),
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: -0.5,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MiniMetric(
                  label: 'Income',
                  amount: income,
                  icon: Icons.arrow_downward_rounded,
                  iconColor: Colors.greenAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniMetric(
                  label: 'Spent',
                  amount: expense,
                  icon: Icons.arrow_upward_rounded,
                  iconColor: const Color(0xFFFF8A80),
                ),
              ),
            ],
          ),
          if (hasPendingSplits && onOpenSplitTab != null) ...[
            const SizedBox(height: 12),
            Material(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: onOpenSplitTab,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.call_split_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          splitNet >= 0
                              ? 'Splits: friends owe you ${CurrencyFormatter.format(splitNet.abs(), trimZeroDecimals: true)}'
                              : 'Splits: you owe ${CurrencyFormatter.format(splitNet.abs(), trimZeroDecimals: true)}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Colors.white.withValues(alpha: 0.8),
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

class _MiniMetric extends StatelessWidget {
  final String label;
  final double amount;
  final IconData icon;
  final Color iconColor;

  const _MiniMetric({
    required this.label,
    required this.amount,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 13, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  CurrencyFormatter.format(amount, trimZeroDecimals: true),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
