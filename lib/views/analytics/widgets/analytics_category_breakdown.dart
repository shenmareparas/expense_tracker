import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/category_icons.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';

/// Category breakdown list with mapped icons, animated bars, and tap-to-filter.
class AnalyticsCategoryBreakdown extends StatelessWidget {
  final List<MapEntry<String, double>> categories;
  final double overallTotal;
  final List<String> selectedCategoryFilters;
  final bool isIncome;
  final ValueChanged<String> onToggleCategory;
  final VoidCallback onClearFilters;

  const AnalyticsCategoryBreakdown({
    super.key,
    required this.categories,
    required this.overallTotal,
    required this.selectedCategoryFilters,
    required this.isIncome,
    required this.onToggleCategory,
    required this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Category Breakdown',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              if (selectedCategoryFilters.isNotEmpty)
                TextButton(
                  onPressed: () {
                    AppHaptics.selectionClick(context);
                    onClearFilters();
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Clear filter',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ...categories.map((entry) {
          final visual = CategoryIcons.forCategory(
            entry.key,
            isIncome: isIncome,
          );
          final ratio = overallTotal > 0 ? entry.value / overallTotal : 0.0;
          final pct = ratio * 100;
          final isSelected = selectedCategoryFilters.contains(entry.key);

          return AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: AppRadii.lgBorder,
              border: Border.all(
                color: isSelected
                    ? theme.colorScheme.primary
                    : semantics.cardBorder,
                width: isSelected ? 1.8 : 1,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: AppRadii.lgBorder,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: AppRadii.lgBorder),
                onTap: () {
                  AppHaptics.selectionClick(context);
                  onToggleCategory(entry.key);
                },
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: visual.color.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: AppRadii.mdBorder,
                  ),
                  alignment: Alignment.center,
                  child: Icon(visual.icon, color: visual.color, size: 22),
                ),
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        entry.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.format(entry.value),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0),
                        backgroundColor: theme.colorScheme.outline.withValues(
                          alpha: 0.08,
                        ),
                        valueColor: AlwaysStoppedAnimation<Color>(visual.color),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${pct.toStringAsFixed(1)}% of total${isSelected ? ' · filtered' : ''}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isSelected
                            ? theme.colorScheme.primary
                            : semantics.mutedText,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
