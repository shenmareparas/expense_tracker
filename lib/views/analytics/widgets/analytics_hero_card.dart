import 'package:material_ui/material_ui.dart';

import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/summary_hero_card.dart';

/// Expressive hero card for Analytics with customizable tab order and rolling totals.
class AnalyticsHeroCard extends StatelessWidget {
  final String selectedCardView;
  final List<String> tabOrder;
  final double income;
  final double expense;
  final double balance;
  final List<TransactionModel> transactions;
  final ValueChanged<String> onTabSelected;

  const AnalyticsHeroCard({
    super.key,
    required this.selectedCardView,
    required this.tabOrder,
    required this.income,
    required this.expense,
    required this.balance,
    required this.transactions,
    required this.onTabSelected,
  });

  static const Map<String, String> _tabLabels = {
    'net': 'Net Balance',
    'expense': 'Expense',
    'income': 'Income',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPositive = balance >= 0;

    final targetAmount = switch (selectedCardView) {
      'income' => income,
      'expense' => expense,
      _ => balance,
    };

    return RepaintBoundary(
      child: SummaryHeroCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Customizable tab bar
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: AppRadii.mdBorder,
              ),
              padding: const EdgeInsets.all(3),
              child: Row(
                children: tabOrder.map((tabKey) {
                  final isSelected = selectedCardView == tabKey;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () {
                        AppHaptics.selectionClick(context);
                        onTabSelected(tabKey);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : Colors.transparent,
                          borderRadius: AppRadii.smBorder,
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.1),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _tabLabels[tabKey] ?? tabKey,
                          style: TextStyle(
                            color: isSelected
                                ? (isDark
                                      ? const Color(0xFF131524)
                                      : theme.colorScheme.primary)
                                : Colors.white.withValues(alpha: 0.72),
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 22),

            // Header row
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: _buildHeader(isPositive),
            ),
            const SizedBox(height: 8),

            // Rolling figure with Indian grouping
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: targetAmount),
              duration: const Duration(milliseconds: 480),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return Text(
                  CurrencyFormatter.format(value),
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: -0.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),

            // Footer with fixed pluralization
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: _buildFooter(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isPositive) {
    final (title, badgeLabel, icon, iconColor) = switch (selectedCardView) {
      'income' => (
        'Total Earnings',
        'Income',
        Icons.arrow_downward_rounded,
        Colors.greenAccent,
      ),
      'expense' => (
        'Total Spending',
        'Expense',
        Icons.arrow_upward_rounded,
        const Color(0xFFFF8A80),
      ),
      _ => (
        'Net Balance',
        isPositive ? 'Surplus' : 'Deficit',
        isPositive ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        Colors.white,
      ),
    };

    return Row(
      key: ValueKey('header_$selectedCardView'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: AppRadii.pillBorder,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: iconColor, size: 14),
              const SizedBox(width: 4),
              Text(
                badgeLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFooter() {
    if (selectedCardView == 'income') {
      final count = transactions.where((t) => t.type == 'income').length;
      final noun = count == 1 ? 'entry' : 'entries';
      return Row(
        key: const ValueKey('footer_income'),
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            color: Colors.white.withValues(alpha: 0.72),
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            'Received across $count $noun',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 13,
            ),
          ),
        ],
      );
    }

    if (selectedCardView == 'expense') {
      final count = transactions.where((t) => t.type == 'expense').length;
      final noun = count == 1 ? 'transaction' : 'transactions';
      return Row(
        key: const ValueKey('footer_expense'),
        children: [
          Icon(
            Icons.shopping_bag_outlined,
            color: Colors.white.withValues(alpha: 0.72),
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            'Spent across $count $noun',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 13,
            ),
          ),
        ],
      );
    }

    final count = transactions.length;
    final noun = count == 1 ? 'transaction' : 'transactions';
    return Row(
      key: const ValueKey('footer_net'),
      children: [
        Icon(
          Icons.swap_horiz_rounded,
          color: Colors.white.withValues(alpha: 0.72),
          size: 16,
        ),
        const SizedBox(width: 8),
        Text(
          'Recorded across $count $noun',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
