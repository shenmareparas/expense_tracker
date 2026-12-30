import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';

/// 2x2 Financial Insights grid replacing developer jargon with actionable metrics.
class AnalyticsInsightsGrid extends StatelessWidget {
  static final DateFormat _shortDateFormat = DateFormat('MMM d');

  final String selectedType;
  final List<String> selectedCategoryFilters;
  final List<MapEntry<DateTime, double>> dailyData;
  final List<MapEntry<String, double>> categories;
  final List<TransactionModel> transactions;
  final double total;
  final double totalIncome;
  final double totalExpense;

  const AnalyticsInsightsGrid({
    super.key,
    required this.selectedType,
    required this.selectedCategoryFilters,
    required this.dailyData,
    required this.categories,
    required this.transactions,
    required this.total,
    required this.totalIncome,
    required this.totalExpense,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final semantics = AppSemanticColors.of(context);

    final positiveDays = dailyData.where((e) => e.value > 0).length;
    final averageDaily = positiveDays > 0 ? total / positiveDays : 0.0;

    MapEntry<DateTime, double>? highestDay;
    if (dailyData.isNotEmpty) {
      highestDay = dailyData.reduce(
        (curr, next) => curr.value > next.value ? curr : next,
      );
    }
    final highestCategory = categories.isNotEmpty ? categories.first : null;

    // 4th card: Savings Rate when income exists, otherwise UPI vs Cash mix.
    String fourthTitle;
    String fourthValue;
    String fourthSubtitle;
    IconData fourthIcon;
    Color fourthColor;

    if (totalIncome > 0 && selectedCategoryFilters.isEmpty) {
      final savingsRate = ((totalIncome - totalExpense) / totalIncome) * 100;
      fourthTitle = 'Savings Rate';
      fourthValue = '${savingsRate.toStringAsFixed(0)}%';
      fourthSubtitle = savingsRate >= 0
          ? 'Income saved this period'
          : 'Spending exceeds income';
      fourthIcon = Icons.savings_rounded;
      fourthColor = savingsRate >= 0 ? semantics.income : semantics.expense;
    } else {
      double upiTotal = 0;
      double cashTotal = 0;
      for (final t in transactions) {
        if (t.type == selectedType) {
          if (t.paymentMethod.toLowerCase() == 'cash') {
            cashTotal += t.amount;
          } else {
            upiTotal += t.amount;
          }
        }
      }
      final methodTotal = upiTotal + cashTotal;
      final upiPct = methodTotal > 0
          ? ((upiTotal / methodTotal) * 100).round()
          : 0;
      final cashPct = methodTotal > 0 ? 100 - upiPct : 0;
      fourthTitle = 'Payment Mix';
      fourthValue = 'UPI $upiPct%';
      fourthSubtitle = 'Cash $cashPct%';
      fourthIcon = Icons.qr_code_2_rounded;
      fourthColor = semantics.upi;
    }

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            'Financial Insights',
            style: theme.textTheme.titleMediumEmphasized?.copyWith(
              fontSize: 18,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _InsightCard(
                title: selectedType == 'expense'
                    ? 'Daily Spend Avg'
                    : 'Daily Income Avg',
                value: CurrencyFormatter.format(
                  averageDaily,
                  trimZeroDecimals: true,
                ),
                subtitle:
                    'Across $positiveDays active ${positiveDays == 1 ? 'day' : 'days'}',
                icon: Icons.calendar_today_rounded,
                color: semantics.upi,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _InsightCard(
                title: 'Highest Day',
                value: highestDay != null && highestDay.value > 0
                    ? CurrencyFormatter.format(
                        highestDay.value,
                        trimZeroDecimals: true,
                      )
                    : CurrencyFormatter.format(0, trimZeroDecimals: true),
                subtitle: highestDay != null && highestDay.value > 0
                    ? _shortDateFormat.format(highestDay.key)
                    : 'No transactions',
                icon: Icons.bolt_rounded,
                color: semantics.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _InsightCard(
                title: selectedCategoryFilters.isEmpty
                    ? 'Top Category'
                    : 'Filtered',
                value: selectedCategoryFilters.isEmpty
                    ? (highestCategory?.key ?? 'None')
                    : selectedCategoryFilters.length == 1
                    ? selectedCategoryFilters.first
                    : '${selectedCategoryFilters.length} Selected',
                subtitle:
                    selectedCategoryFilters.isEmpty &&
                        highestCategory != null &&
                        total > 0
                    ? '${((highestCategory.value / total) * 100).toStringAsFixed(0)}% of total'
                    : selectedCategoryFilters.isNotEmpty
                    ? 'Drill-down active'
                    : 'No entries',
                icon: Icons.pie_chart_rounded,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _InsightCard(
                title: fourthTitle,
                value: fourthValue,
                subtitle: fourthSubtitle,
                icon: fourthIcon,
                color: fourthColor,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _InsightCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _InsightCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(color: semantics.cardBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: AppRadii.smBorder,
              ),
              child: Icon(icon, color: color, size: 16),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  title,
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(color: semantics.mutedText, fontSize: 10),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
