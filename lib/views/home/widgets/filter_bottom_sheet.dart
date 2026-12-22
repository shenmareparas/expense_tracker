import 'package:material_ui/material_ui.dart';

import '../../../utils/haptics.dart';
import '../../../widgets/transaction_filter_controls.dart';

import 'package:provider/provider.dart';

import '../../../viewmodels/transaction_viewmodel.dart';
import '../../../viewmodels/category_viewmodel.dart';

/// Shows the filter bottom sheet for transactions.
void showFilterBottomSheet(
  BuildContext context,
  TransactionViewModel viewModel,
) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) {
      String? selectedType = viewModel.filterType;
      String? selectedPaymentMethod = viewModel.filterPaymentMethod;
      List<String> selectedCategories = List.from(viewModel.filterCategories);
      DateTime? selectedStartDate = viewModel.filterStartDate;
      DateTime? selectedEndDate = viewModel.filterEndDate;

      return StatefulBuilder(
        builder: (context, setState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          final categoryViewModel = context.read<CategoryViewModel>();

          final activeFilterCount =
              (selectedType != null ? 1 : 0) +
              (selectedPaymentMethod != null ? 1 : 0) +
              selectedCategories.length +
              (selectedStartDate != null || selectedEndDate != null ? 1 : 0);

          Future<void> pickDateRange() async {
            final now = DateTime.now();
            final today = DateTime(now.year, now.month, now.day);
            final initialRange =
                (selectedStartDate != null && selectedEndDate != null)
                ? DateTimeRange(
                    start: selectedStartDate!,
                    end: selectedEndDate!,
                  )
                : DateTimeRange(
                    start: today.subtract(const Duration(days: 7)),
                    end: today,
                  );

            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: today,
              initialDateRange: initialRange,
              builder: (context, child) {
                final t = Theme.of(context);
                return Theme(
                  data: t.copyWith(
                    appBarTheme: AppBarTheme(
                      backgroundColor: t.colorScheme.primary,
                      foregroundColor: t.colorScheme.onPrimary,
                    ),
                  ),
                  child: child!,
                );
              },
            );

            if (picked != null && context.mounted) {
              setState(() {
                selectedStartDate = picked.start;
                selectedEndDate = picked.end;
              });
            }
          }

          // Get categories list depending on the selected transaction type
          List<String> displayCategories;
          if (selectedType == 'income') {
            displayCategories = categoryViewModel.incomeCategories;
          } else if (selectedType == 'expense' || selectedType == 'split') {
            displayCategories = categoryViewModel.expenseCategories;
          } else {
            // If Type is 'All' (null), combine and deduplicate categories while maintaining settings order (expense first)
            displayCategories = {
              ...categoryViewModel.expenseCategories,
              ...categoryViewModel.incomeCategories,
            }.toList();
          }

          // Filter out any selected categories that are no longer in displayCategories
          selectedCategories = selectedCategories
              .where((c) => displayCategories.contains(c))
              .toList();

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.88,
            ),
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Drag Handle Indicator
                    const SheetDragHandle(),

                    // Header with Icon, Title, Active Count, and Close Button
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color: colorScheme.onPrimaryContainer,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Filter Transactions',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  activeFilterCount == 0
                                      ? 'No active filters'
                                      : '$activeFilterCount ${activeFilterCount == 1 ? 'filter' : 'filters'} selected',
                                  style: TextStyle(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                            style: IconButton.styleFrom(
                              backgroundColor: colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              padding: const EdgeInsets.all(8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 20),

                    Flexible(
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Type Label
                            const FilterSectionLabel('TRANSACTION TYPE'),

                            // SegmentedButton matching AddTransactionPage
                            TransactionTypeSegmented(
                              selectedType: selectedType,
                              onChanged: (value) {
                                setState(() {
                                  selectedType = value;
                                });
                              },
                            ),
                            const SizedBox(height: 20),

                            // Payment Method Filter
                            const FilterSectionLabel('PAYMENT METHOD'),
                            PaymentMethodSegmented(
                              selectedMethod: selectedPaymentMethod,
                              onChanged: (value) {
                                setState(() {
                                  selectedPaymentMethod = value;
                                });
                              },
                            ),
                            const SizedBox(height: 22),

                            // Category Filter
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const FilterSectionLabel('CATEGORY'),
                                if (selectedCategories.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      AppHaptics.selectionClick(context);
                                      setState(() {
                                        selectedCategories.clear();
                                      });
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Text(
                                        'Clear (${selectedCategories.length})',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            CategoryChoiceChipBar(
                              categories: displayCategories,
                              selectedCategories: selectedCategories,
                              onClear: () =>
                                  setState(() => selectedCategories.clear()),
                              onToggle: (category, selected) {
                                setState(() {
                                  if (selected) {
                                    selectedCategories.add(category);
                                  } else {
                                    selectedCategories.remove(category);
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: 22),

                            // Date Range Label
                            const FilterSectionLabel('DATE RANGE'),

                            // Quick Date Range Presets using sliding Period Selector
                            DateRangeSelector(
                              startDate: selectedStartDate,
                              endDate: selectedEndDate,
                              onRangeChanged: (start, end) {
                                setState(() {
                                  selectedStartDate = start;
                                  selectedEndDate = end;
                                });
                              },
                            ),
                            const SizedBox(height: 16),

                            // Date Fields Row
                            Row(
                              children: [
                                buildDateRangePickerField(
                                  context: context,
                                  label: 'Start Date',
                                  selectedDate: selectedStartDate,
                                  onTap: pickDateRange,
                                  onClear: () {
                                    setState(() {
                                      selectedStartDate = null;
                                    });
                                  },
                                ),
                                const SizedBox(width: 12),
                                buildDateRangePickerField(
                                  context: context,
                                  label: 'End Date',
                                  selectedDate: selectedEndDate,
                                  onTap: pickDateRange,
                                  onClear: () {
                                    setState(() {
                                      selectedEndDate = null;
                                    });
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),

                    // Pinned Actions Footer
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          top: BorderSide(
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.1,
                            ),
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                AppHaptics.selectionClick(context);
                                setState(() {
                                  selectedType = null;
                                  selectedPaymentMethod = null;
                                  selectedCategories.clear();
                                  selectedStartDate = null;
                                  selectedEndDate = null;
                                });
                              },
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                side: BorderSide(
                                  color: theme.colorScheme.outline.withValues(
                                    alpha: 0.4,
                                  ),
                                ),
                              ),
                              child: Text(
                                'Clear All',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () async {
                                AppHaptics.mediumImpact(context);
                                viewModel.setFilters(
                                  type: selectedType,
                                  categories: selectedCategories,
                                  paymentMethod: selectedPaymentMethod,
                                  startDate: selectedStartDate,
                                  endDate: selectedEndDate,
                                );
                                await viewModel.loadTransactions(
                                  forceRefresh: true,
                                );
                                if (context.mounted) {
                                  Navigator.pop(context);
                                }
                              },
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: const Text(
                                'Apply',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

Widget buildDateRangePickerField({
  required BuildContext context,
  required String label,
  required DateTime? selectedDate,
  required VoidCallback onTap,
  required VoidCallback onClear,
}) {
  final theme = Theme.of(context);
  return Expanded(
    child: Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: InkWell(
        onTap: () {
          AppHaptics.selectionClick(context);
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selectedDate != null
                          ? '${selectedDate.day}/${selectedDate.month}/${selectedDate.year}'
                          : 'Select Date',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: selectedDate != null
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurface.withValues(
                                alpha: 0.4,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
              if (selectedDate != null)
                GestureDetector(
                  onTap: () {
                    AppHaptics.selectionClick(context);
                    onClear();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(4.0),
                    child: Icon(
                      Icons.cancel_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// DateRangeSelector — holds period derivation and calls [onRangeChanged]
// with the computed start/end DateTimes whenever a preset or custom range is picked.
// ─────────────────────────────────────────────────────────────────────────────

typedef RangeCallback = void Function(DateTime? start, DateTime? end);

class DateRangeSelector extends StatefulWidget {
  const DateRangeSelector({
    super.key,
    required this.startDate,
    required this.endDate,
    required this.onRangeChanged,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final RangeCallback onRangeChanged;

  @override
  State<DateRangeSelector> createState() => _DateRangeSelectorState();
}

class _DateRangeSelectorState extends State<DateRangeSelector> {
  static const _periods = [
    {'id': '7days', 'label': '7 Days'},
    {'id': '30days', 'label': '30 Days'},
    {'id': 'month', 'label': 'Month'},
    {'id': 'year', 'label': 'Year'},
    {'id': 'custom', 'label': 'Custom'},
  ];

  /// Derives the active period label from the given start/end dates.
  String _derivePeriod(DateTime? start, DateTime? end) {
    if (start == null && end == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);

    final endMatches =
        end != null &&
        end.day == todayEnd.day &&
        end.month == todayEnd.month &&
        end.year == todayEnd.year;

    if (!endMatches) return 'custom';
    if (start == today.subtract(const Duration(days: 6))) return '7days';
    if (start == today.subtract(const Duration(days: 29))) return '30days';
    if (start == DateTime(now.year, now.month, 1)) return 'month';
    if (start == DateTime(now.year, 1, 1)) return 'year';
    return 'custom';
  }

  void _applyPreset(String id) {
    AppHaptics.selectionClick(context);
    if (id == 'custom') {
      _pickCustomRange();
      return;
    }

    final now = DateTime.now();
    final endDate = DateTime(now.year, now.month, now.day, 23, 59, 59);
    late DateTime startDate;

    switch (id) {
      case '7days':
        startDate = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
      case '30days':
        startDate = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 29));
      case 'month':
        startDate = DateTime(now.year, now.month, 1);
      case 'year':
        startDate = DateTime(now.year, 1, 1);
      default:
        return;
    }
    widget.onRangeChanged(startDate, endDate);
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: widget.startDate ?? today.subtract(const Duration(days: 7)),
        end: widget.endDate ?? today,
      ),
      builder: (context, child) {
        final theme = Theme.of(context);
        return Theme(
          data: theme.copyWith(
            appBarTheme: AppBarTheme(
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      widget.onRangeChanged(
        picked.start,
        DateTime(picked.end.year, picked.end.month, picked.end.day, 23, 59, 59),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activePeriod = _derivePeriod(widget.startDate, widget.endDate);

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: _periods.map((p) {
          final isSelected = activePeriod == p['id'];
          return Expanded(
            child: GestureDetector(
              onTap: () => _applyPreset(p['id']!),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  p['label']!,
                  style: TextStyle(
                    fontWeight: isSelected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
