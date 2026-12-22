import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/haptics.dart';
import '../../../viewmodels/transaction_viewmodel.dart';

/// Displays active transaction filters as dismissible chips below the AppBar.
class ActiveFilterChipsBar extends StatelessWidget {
  static final DateFormat _shortDateFormat = DateFormat('d MMM');

  final TransactionViewModel viewModel;

  const ActiveFilterChipsBar({super.key, required this.viewModel});

  static bool hasActiveFilters(TransactionViewModel vm) {
    return vm.filterType != null ||
        vm.filterPaymentMethod != null ||
        vm.filterCategories.isNotEmpty ||
        vm.filterStartDate != null ||
        vm.filterEndDate != null;
  }

  @override
  Widget build(BuildContext context) {
    if (!hasActiveFilters(viewModel)) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final chips = <Widget>[];

    if (viewModel.filterType != null) {
      final label = switch (viewModel.filterType) {
        'income' => 'Income',
        'expense' => 'Expense',
        'split' => 'Split',
        _ => viewModel.filterType!,
      };
      final color = switch (viewModel.filterType) {
        'income' => semantics.income,
        'expense' => semantics.expense,
        'split' => semantics.warning,
        _ => theme.colorScheme.primary,
      };
      chips.add(
        _RemovableChip(
          label: label,
          color: color,
          onDeleted: () async {
            AppHaptics.selectionClick(context);
            viewModel.setFilters(
              type: null,
              categories: viewModel.filterCategories,
              paymentMethod: viewModel.filterPaymentMethod,
              startDate: viewModel.filterStartDate,
              endDate: viewModel.filterEndDate,
            );
            await viewModel.loadTransactions(forceRefresh: true);
          },
        ),
      );
    }

    if (viewModel.filterPaymentMethod != null) {
      final isCash = viewModel.filterPaymentMethod!.toLowerCase() == 'cash';
      chips.add(
        _RemovableChip(
          label: isCash ? 'Cash' : 'UPI',
          color: isCash ? semantics.cash : semantics.upi,
          onDeleted: () async {
            AppHaptics.selectionClick(context);
            viewModel.setFilters(
              type: viewModel.filterType,
              categories: viewModel.filterCategories,
              paymentMethod: null,
              startDate: viewModel.filterStartDate,
              endDate: viewModel.filterEndDate,
            );
            await viewModel.loadTransactions(forceRefresh: true);
          },
        ),
      );
    }

    if (viewModel.filterStartDate != null || viewModel.filterEndDate != null) {
      final start = viewModel.filterStartDate;
      final end = viewModel.filterEndDate;
      final label = (start != null && end != null)
          ? '${_shortDateFormat.format(start)} – ${_shortDateFormat.format(end)}'
          : (start != null
                ? 'From ${_shortDateFormat.format(start)}'
                : 'Until ${_shortDateFormat.format(end!)}');
      chips.add(
        _RemovableChip(
          label: label,
          color: theme.colorScheme.primary,
          onDeleted: () async {
            AppHaptics.selectionClick(context);
            viewModel.setFilters(
              type: viewModel.filterType,
              categories: viewModel.filterCategories,
              paymentMethod: viewModel.filterPaymentMethod,
              startDate: null,
              endDate: null,
            );
            await viewModel.loadTransactions(forceRefresh: true);
          },
        ),
      );
    }

    for (final cat in viewModel.filterCategories) {
      chips.add(
        _RemovableChip(
          label: cat,
          color: theme.colorScheme.primary,
          onDeleted: () async {
            AppHaptics.selectionClick(context);
            final updated = List<String>.from(viewModel.filterCategories)
              ..remove(cat);
            viewModel.setFilters(
              type: viewModel.filterType,
              categories: updated,
              paymentMethod: viewModel.filterPaymentMethod,
              startDate: viewModel.filterStartDate,
              endDate: viewModel.filterEndDate,
            );
            await viewModel.loadTransactions(forceRefresh: true);
          },
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          for (final chip in chips) ...[chip, const SizedBox(width: 8)],
          ActionChip(
            label: const Text('Clear all'),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: semantics.expense,
            ),
            side: BorderSide(color: semantics.expense.withValues(alpha: 0.3)),
            shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
            onPressed: () async {
              AppHaptics.selectionClick(context);
              viewModel.clearFilters();
              await viewModel.loadTransactions(forceRefresh: true);
            },
          ),
        ],
      ),
    );
  }
}

class _RemovableChip extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onDeleted;

  const _RemovableChip({
    required this.label,
    required this.color,
    required this.onDeleted,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InputChip(
      label: Text(label),
      onDeleted: onDeleted,
      deleteIcon: Icon(Icons.close_rounded, size: 15, color: color),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      backgroundColor: color.withValues(alpha: isDark ? 0.2 : 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.35)),
      shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    );
  }
}
