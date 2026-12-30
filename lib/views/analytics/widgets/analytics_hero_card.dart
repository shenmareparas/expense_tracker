import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../widgets/summary_hero_card.dart';

/// Flat M3 tonal hero card for Analytics matching the period selector and app cards.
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
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPositive = balance >= 0;

    final accentColor = switch (selectedCardView) {
      'income' => semantics.income,
      'expense' => semantics.expense,
      _ =>
        balance.abs() < 0.005
            ? theme.colorScheme.primary
            : (isPositive ? semantics.income : semantics.expense),
    };

    final targetAmount = switch (selectedCardView) {
      'income' => income,
      'expense' => expense,
      _ => balance,
    };

    return RepaintBoundary(
      child: SummaryHeroCard(
        padding: const EdgeInsets.all(18),
        accentColor: accentColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Unified segmented tab bar matching AnalyticsPage period selector
            Container(
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.55,
                      ),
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
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? (isDark
                                    ? const Color(0xFF1A1A20)
                                    : theme.colorScheme.surface)
                              : Colors.transparent,
                          borderRadius: AppRadii.smBorder,
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.25 : 0.06,
                                    ),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _tabLabels[tabKey] ?? tabKey,
                          style: TextStyle(
                            color: isSelected
                                ? accentColor
                                : theme.colorScheme.onSurfaceVariant,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),

            // Header row
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: _buildHeader(theme, accentColor, isPositive),
            ),
            const SizedBox(height: 6),

            // Rolling figure with semantic accent color & Indian grouping
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: targetAmount),
              duration: const Duration(milliseconds: 480),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return Text(
                  CurrencyFormatter.format(value),
                  style: Theme.of(context).textTheme.displaySmallEmphasized
                      ?.copyWith(
                        fontSize: 34,
                        color:
                            selectedCardView == 'net' && balance.abs() < 0.005
                            ? theme.colorScheme.onSurface
                            : accentColor,
                        letterSpacing: -0.8,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                );
              },
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: semantics.cardBorder),
            const SizedBox(height: 12),

            // Footer with fixed pluralization
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: _buildFooter(theme, accentColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, Color accentColor, bool isPositive) {
    final (title, badgeLabel, icon) = switch (selectedCardView) {
      'income' => ('Total Earnings', 'Income', Icons.arrow_downward_rounded),
      'expense' => ('Total Spending', 'Expense', Icons.arrow_upward_rounded),
      _ => (
        'Net Balance',
        balance.abs() < 0.005
            ? 'Balanced'
            : (isPositive ? 'Surplus' : 'Deficit'),
        balance.abs() < 0.005
            ? Icons.horizontal_rule_rounded
            : (isPositive
                  ? Icons.trending_up_rounded
                  : Icons.trending_down_rounded),
      ),
    };

    return Row(
      key: ValueKey('header_$selectedCardView'),
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        HeroStatusPill(label: badgeLabel, icon: icon, color: accentColor),
      ],
    );
  }

  Widget _buildFooter(ThemeData theme, Color accentColor) {
    final (icon, text, keyName) = switch (selectedCardView) {
      'income' => () {
        final count = transactions.where((t) => t.type == 'income').length;
        final noun = count == 1 ? 'entry' : 'entries';
        return (
          Icons.check_circle_outline_rounded,
          'Received across $count $noun',
          'footer_income',
        );
      }(),
      'expense' => () {
        final count = transactions.where((t) => t.type == 'expense').length;
        final noun = count == 1 ? 'transaction' : 'transactions';
        return (
          Icons.shopping_bag_outlined,
          'Spent across $count $noun',
          'footer_expense',
        );
      }(),
      _ => () {
        final count = transactions.length;
        final noun = count == 1 ? 'transaction' : 'transactions';
        return (
          Icons.swap_horiz_rounded,
          'Recorded across $count $noun',
          'footer_net',
        );
      }(),
    };

    return Row(
      key: ValueKey(keyName),
      children: [
        Icon(icon, color: accentColor, size: 16),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
