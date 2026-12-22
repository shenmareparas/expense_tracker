import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/haptics.dart';

/// Shared uppercase micro-label used in filter and export modal sheets.
class FilterSectionLabel extends StatelessWidget {
  final String title;
  final EdgeInsetsGeometry padding;

  const FilterSectionLabel(
    this.title, {
    super.key,
    this.padding = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

/// Shared modal bottom sheet drag handle.
class SheetDragHandle extends StatelessWidget {
  final EdgeInsetsGeometry margin;

  const SheetDragHandle({
    super.key,
    this.margin = const EdgeInsets.only(top: 12, bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: margin,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurfaceVariant
              .withValues(alpha: 0.35),
          borderRadius: AppRadii.pillBorder,
        ),
      ),
    );
  }
}

/// Shared transaction type segmented control (`All`, `Expense`, `Income`, `Split`).
class TransactionTypeSegmented extends StatelessWidget {
  final String? selectedType;
  final ValueChanged<String?> onChanged;

  const TransactionTypeSegmented({
    super.key,
    required this.selectedType,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final typeAccent = switch (selectedType) {
      'income' => semantics.income,
      'expense' => semantics.expense,
      'split' => semantics.warning,
      _ => theme.colorScheme.primary,
    };

    return SegmentedButton<String?>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: null, label: Text('All')),
        ButtonSegment(value: 'expense', label: Text('Expense')),
        ButtonSegment(value: 'income', label: Text('Income')),
        ButtonSegment(value: 'split', label: Text('Split')),
      ],
      selected: {selectedType},
      onSelectionChanged: (selection) {
        AppHaptics.selectionClick(context);
        onChanged(selection.first);
      },
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: typeAccent.withValues(
          alpha: isDark ? 0.22 : 0.14,
        ),
        selectedForegroundColor: typeAccent,
        side: BorderSide(color: semantics.cardBorder),
      ),
    );
  }
}

/// Shared payment method segmented control (`All`, `UPI`, `Cash`).
class PaymentMethodSegmented extends StatelessWidget {
  final String? selectedMethod;
  final ValueChanged<String?> onChanged;

  const PaymentMethodSegmented({
    super.key,
    required this.selectedMethod,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final methodAccent = switch (selectedMethod) {
      'upi' => semantics.upi,
      'cash' => semantics.cash,
      _ => theme.colorScheme.primary,
    };

    return SegmentedButton<String?>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(value: null, label: Text('All')),
        ButtonSegment(
          value: 'upi',
          label: Text('UPI'),
          icon: Icon(Icons.qr_code_2_rounded, size: 18),
        ),
        ButtonSegment(
          value: 'cash',
          label: Text('Cash'),
          icon: Icon(Icons.payments_outlined, size: 18),
        ),
      ],
      selected: {selectedMethod},
      onSelectionChanged: (selection) {
        AppHaptics.selectionClick(context);
        onChanged(selection.first);
      },
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: methodAccent.withValues(
          alpha: isDark ? 0.22 : 0.14,
        ),
        selectedForegroundColor: methodAccent,
        side: BorderSide(color: semantics.cardBorder),
      ),
    );
  }
}

/// Shared single-row horizontal category filter chips with an `All` chip.
class CategoryChoiceChipBar extends StatelessWidget {
  final List<String> categories;
  final Iterable<String> selectedCategories;
  final VoidCallback onClear;
  final void Function(String category, bool selected) onToggle;

  const CategoryChoiceChipBar({
    super.key,
    required this.categories,
    required this.selectedCategories,
    required this.onClear,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedSet = selectedCategories is Set<String>
        ? selectedCategories as Set<String>
        : selectedCategories.toSet();
    final isAllSelected = selectedSet.isEmpty;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              visualDensity: VisualDensity.compact,
              selected: isAllSelected,
              selectedColor: colorScheme.primary.withValues(alpha: 0.15),
              labelStyle: TextStyle(
                fontSize: 13,
                fontWeight: isAllSelected ? FontWeight.bold : FontWeight.normal,
                color: isAllSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
              onSelected: (_) {
                AppHaptics.selectionClick(context);
                onClear();
              },
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillBorder,
              ),
              showCheckmark: false,
            ),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category),
                visualDensity: VisualDensity.compact,
                selected: selectedSet.contains(category),
                selectedColor: colorScheme.primary.withValues(alpha: 0.15),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: selectedSet.contains(category)
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: selectedSet.contains(category)
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                onSelected: (selected) {
                  AppHaptics.selectionClick(context);
                  onToggle(category, selected);
                },
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillBorder,
                ),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }
}
