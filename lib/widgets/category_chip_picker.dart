import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/category_icons.dart';
import '../utils/haptics.dart';

/// Horizontal scrollable category chip picker with a "More" sheet fallback.
class CategoryChipPicker extends StatelessWidget {
  final List<String> categories;
  final String? selectedCategory;
  final bool isIncome;
  final ValueChanged<String> onSelected;
  final int maxInlineCount;

  const CategoryChipPicker({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.onSelected,
    this.isIncome = false,
    this.maxInlineCount = 12,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (categories.isEmpty) {
      return Text(
        'No categories available',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }

    // Always ensure currently selected category is visible inline.
    final effectiveList = <String>[...categories];
    if (selectedCategory != null && !effectiveList.contains(selectedCategory)) {
      effectiveList.insert(0, selectedCategory!);
    }

    final showMoreButton = effectiveList.length > maxInlineCount;
    final inlineItems = showMoreButton
        ? effectiveList.take(maxInlineCount).toList()
        : effectiveList;
    if (showMoreButton &&
        selectedCategory != null &&
        !inlineItems.contains(selectedCategory)) {
      inlineItems.removeLast();
      inlineItems.insert(0, selectedCategory!);
    }

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: inlineItems.length + (showMoreButton ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (showMoreButton && index == inlineItems.length) {
            return ActionChip(
              avatar: Icon(
                Icons.grid_view_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              label: const Text('More'),
              onPressed: () => _showAllCategoriesSheet(context, effectiveList),
              shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
              side: BorderSide(
                color: theme.colorScheme.outline.withValues(alpha: 0.2),
              ),
              backgroundColor: theme.colorScheme.surface,
            );
          }

          final category = inlineItems[index];
          final visual = CategoryIcons.forCategory(
            category,
            isIncome: isIncome,
          );
          final isSelected = selectedCategory == category;

          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: isSelected
                  ? visual.color.withValues(alpha: isDark ? 0.24 : 0.14)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          )),
              borderRadius: AppRadii.pillBorder,
              border: Border.all(
                color: isSelected
                    ? visual.color.withValues(alpha: isDark ? 0.7 : 0.55)
                    : Colors.transparent,
                width: 1.4,
              ),
            ),
            child: InkWell(
              onTap: () {
                AppHaptics.selectionClick(context);
                onSelected(category);
              },
              borderRadius: AppRadii.pillBorder,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      visual.icon,
                      size: 16,
                      color: isSelected
                          ? visual.color
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      category,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? (isDark
                                  ? Color.lerp(visual.color, Colors.white, 0.3)
                                  : Color.lerp(visual.color, Colors.black, 0.2))
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAllCategoriesSheet(
    BuildContext context,
    List<String> allCategories,
  ) {
    AppHaptics.selectionClick(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.35,
                    ),
                    borderRadius: AppRadii.pillBorder,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Select Category',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(ctx),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: allCategories.map((category) {
                        final visual = CategoryIcons.forCategory(
                          category,
                          isIncome: isIncome,
                        );
                        final isSelected = selectedCategory == category;
                        return InkWell(
                          onTap: () {
                            AppHaptics.selectionClick(ctx);
                            onSelected(category);
                            Navigator.pop(ctx);
                          },
                          borderRadius: AppRadii.mdBorder,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? visual.color.withValues(
                                      alpha: isDark ? 0.25 : 0.14,
                                    )
                                  : theme.colorScheme.surfaceContainerHighest
                                        .withValues(alpha: isDark ? 0.35 : 0.5),
                              borderRadius: AppRadii.mdBorder,
                              border: Border.all(
                                color: isSelected
                                    ? visual.color
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(visual.icon, size: 18, color: visual.color),
                                const SizedBox(width: 8),
                                Text(
                                  category,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
