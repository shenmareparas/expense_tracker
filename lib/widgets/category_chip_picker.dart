import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/category_icons.dart';
import '../utils/haptics.dart';

/// Horizontal scrollable category chip picker with a "More" sheet fallback.
///
/// Automatically scrolls the currently selected category into view on initial
/// mount (e.g. when editing an existing transaction) and whenever the
/// selection changes externally (e.g. from the "More" sheet).
class CategoryChipPicker extends StatefulWidget {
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
  State<CategoryChipPicker> createState() => _CategoryChipPickerState();
}

class _CategoryChipPickerState extends State<CategoryChipPicker> {
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _chipKeys = {};

  @override
  void initState() {
    super.initState();
    _scheduleScrollToSelected(animate: false);
  }

  @override
  void didUpdateWidget(covariant CategoryChipPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedCategory != widget.selectedCategory ||
        oldWidget.categories.length != widget.categories.length) {
      _scheduleScrollToSelected(animate: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  GlobalKey _keyFor(String category) =>
      _chipKeys.putIfAbsent(category, () => GlobalKey());

  void _scheduleScrollToSelected({required bool animate}) {
    final selected = widget.selectedCategory;
    if (selected == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _chipKeys[selected]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.35,
        duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (widget.categories.isEmpty) {
      return Text(
        'No categories available',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }

    // Always ensure currently selected category is present inline.
    final effectiveList = <String>[...widget.categories];
    if (widget.selectedCategory != null &&
        !effectiveList.contains(widget.selectedCategory)) {
      effectiveList.insert(0, widget.selectedCategory!);
    }

    final showMoreButton = effectiveList.length > widget.maxInlineCount;
    final inlineItems = showMoreButton
        ? effectiveList.take(widget.maxInlineCount).toList()
        : effectiveList;
    if (showMoreButton &&
        widget.selectedCategory != null &&
        !inlineItems.contains(widget.selectedCategory)) {
      inlineItems.removeLast();
      inlineItems.insert(0, widget.selectedCategory!);
    }

    // Use Row inside SingleChildScrollView (bounded by maxInlineCount) so every
    // inline chip has a live GlobalKey context for reliable ensureVisible.
    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            for (int index = 0; index < inlineItems.length; index++) ...[
              if (index > 0) const SizedBox(width: 8),
              _buildChip(
                context,
                category: inlineItems[index],
                theme: theme,
                isDark: isDark,
              ),
            ],
            if (showMoreButton) ...[
              const SizedBox(width: 8),
              ActionChip(
                avatar: Icon(
                  Icons.grid_view_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                label: const Text('More'),
                onPressed: () =>
                    _showAllCategoriesSheet(context, effectiveList),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadii.pillBorder,
                ),
                side: BorderSide(
                  color: theme.colorScheme.outline.withValues(alpha: 0.2),
                ),
                backgroundColor: theme.colorScheme.surface,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildChip(
    BuildContext context, {
    required String category,
    required ThemeData theme,
    required bool isDark,
  }) {
    final visual = CategoryIcons.forCategory(
      category,
      isIncome: widget.isIncome,
    );
    final isSelected = widget.selectedCategory == category;

    return AnimatedContainer(
      key: _keyFor(category),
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
      child: Material(
        type: MaterialType.transparency,
        borderRadius: AppRadii.pillBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            AppHaptics.selectionClick(context);
            widget.onSelected(category);
          },
          borderRadius: AppRadii.pillBorder,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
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
                          isIncome: widget.isIncome,
                        );
                        final isSelected = widget.selectedCategory == category;
                        return InkWell(
                          onTap: () {
                            AppHaptics.selectionClick(ctx);
                            widget.onSelected(category);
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
                                Icon(
                                  visual.icon,
                                  size: 18,
                                  color: visual.color,
                                ),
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
