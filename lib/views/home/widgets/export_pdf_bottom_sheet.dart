import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../viewmodels/category_viewmodel.dart';
import '../../../viewmodels/split_viewmodel.dart';
import '../../../viewmodels/transaction_viewmodel.dart';
import '../../../widgets/top_toast.dart';
import 'filter_bottom_sheet.dart';

/// Bottom sheet dialog allowing users to configure filters and export transactions to PDF.
void showExportPdfBottomSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => const _ExportPdfSheet(),
  );
}

class _ExportPdfSheet extends StatefulWidget {
  const _ExportPdfSheet();

  @override
  State<_ExportPdfSheet> createState() => _ExportPdfSheetState();
}

class _ExportPdfSheetState extends State<_ExportPdfSheet> {
  static final DateFormat _fileDateFormat = DateFormat('yyyyMMdd_HHmmss');

  // Filters
  String _datePreset = 'This Month'; // 'All Time', 'This Month', 'Last Month', 'This Year', 'Custom'
  DateTime? _startDate;
  DateTime? _endDate;

  String? _selectedType; // null = all, 'expense', 'income'
  String? _selectedPaymentMethod; // null = all, 'upi', 'cash'
  final Set<String> _selectedCategories = {};

  bool _isGenerating = false;
  String _activeAction = ''; // 'view', 'share', 'save'

  @override
  void initState() {
    super.initState();
    _applyDatePreset('Last 7 Days');
  }

  void _applyDatePreset(String preset) {
    final now = DateTime.now();
    setState(() {
      _datePreset = preset;
      if (preset == 'Last 7 Days') {
        _startDate = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
        _endDate = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
      } else if (preset == 'This Month') {
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
      } else if (preset == 'Last Month') {
        final lastMonth = DateTime(now.year, now.month - 1, 1);
        _startDate = DateTime(lastMonth.year, lastMonth.month, 1);
        _endDate = DateTime(
          lastMonth.year,
          lastMonth.month + 1,
          0,
          23,
          59,
          59,
          999,
        );
      } else if (preset == 'This Year') {
        _startDate = DateTime(now.year, 1, 1);
        _endDate = DateTime(now.year, 12, 31, 23, 59, 59, 999);
      } else if (preset == 'All Time') {
        _startDate = null;
        _endDate = null;
      }
    });
  }

  Future<void> _selectCustomDateRange() async {
    AppHaptics.selectionClick(context);
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: (_startDate != null && _endDate != null)
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : DateTimeRange(start: DateTime(now.year, now.month, 1), end: now),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme
                .copyWith(primary: Theme.of(context).colorScheme.primary),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      setState(() {
        _datePreset = 'Custom';
        _startDate = DateTime(
          picked.start.year,
          picked.start.month,
          picked.start.day,
          0,
          0,
          0,
        );
        _endDate = DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
          23,
          59,
          59,
          999,
        );
      });
    }
  }

  Future<void> _handleExport(String action) async {
    final txVm = Provider.of<TransactionViewModel>(context, listen: false);
    final splitVm = Provider.of<SplitViewModel>(context, listen: false);

    setState(() {
      _isGenerating = true;
      _activeAction = action;
    });

    try {
      final title = _datePreset == 'Custom'
          ? 'Transaction Statement'
          : 'Statement - $_datePreset';
      final fileName =
          'ExpenseTracker_${_fileDateFormat.format(DateTime.now())}.pdf';

      Rect? origin;
      if (action == 'share') {
        AppHaptics.mediumImpact(context);
        final box = context.findRenderObject() as RenderBox?;
        if (box != null) {
          origin = box.localToGlobal(Offset.zero) & box.size;
        }
      } else if (action == 'view') {
        AppHaptics.selectionClick(context);
      } else if (action == 'save') {
        AppHaptics.vibrate(context);
      }

      final catList = _selectedCategories.isEmpty
          ? null
          : _selectedCategories.toList();
      final borrowerSplits = splitVm.getBorrowerSplitTransactions(
        type: _selectedType,
        categories: catList,
        paymentMethod: _selectedPaymentMethod,
        startDate: _startDate,
        endDate: _endDate,
        existingTransactions: txVm.transactions,
      );

      final outcome = await txVm.exportTransactionsPdf(
        action: action,
        title: title,
        fileName: fileName,
        type: _selectedType,
        categories: catList,
        paymentMethod: _selectedPaymentMethod,
        startDate: _startDate,
        endDate: _endDate,
        sharePositionOrigin: origin,
        extraBorrowerSplits: borrowerSplits,
      );

      if (!mounted) return;

      if (outcome.isEmpty) {
        _showStatusToast(
          context,
          message: 'No transactions found matching the selected filters.',
          icon: Icons.info_outline_rounded,
          isError: true,
        );
        return;
      }

      if (action == 'view') {
        if (outcome.viewErrorMessage != null) {
          _showStatusToast(
            context,
            message: 'Could not open PDF: ${outcome.viewErrorMessage}',
            icon: Icons.warning_amber_rounded,
            isError: true,
          );
        } else {
          _showStatusToast(
            context,
            message: 'Opening PDF document...',
            icon: Icons.visibility_rounded,
            isError: false,
          );
        }
      } else if (action == 'share') {
        _showStatusToast(
          context,
          message: 'Sharing statement...',
          icon: Icons.share_rounded,
          isError: false,
        );
      } else if (action == 'save' && outcome.savedPath != null) {
        _showStatusToast(
          context,
          message: 'PDF saved successfully to:\n${outcome.savedPath}',
          icon: Icons.check_circle_rounded,
          isError: false,
          duration: const Duration(seconds: 4),
        );
      }
    } catch (_) {
      if (mounted) {
        _showStatusToast(
          context,
          message: 'Failed to export PDF. Please try again.',
          icon: Icons.error_outline_rounded,
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _activeAction = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final typeAccent = switch (_selectedType) {
      'income' => semantics.income,
      'expense' => semantics.expense,
      'split' => Colors.orange,
      _ => colorScheme.primary,
    };
    final methodAccent = switch (_selectedPaymentMethod) {
      'upi' => semantics.upi,
      'cash' => semantics.cash,
      _ => colorScheme.primary,
    };
    final txVm = context.watch<TransactionViewModel>();
    final splitVm = context.watch<SplitViewModel>();
    final catVm = context.watch<CategoryViewModel>();

    final catList = _selectedCategories.isEmpty
        ? null
        : _selectedCategories.toList();
    final borrowerSplits = splitVm.getBorrowerSplitTransactions(
      type: _selectedType,
      categories: catList,
      paymentMethod: _selectedPaymentMethod,
      startDate: _startDate,
      endDate: _endDate,
      existingTransactions: txVm.transactions,
    );
    final matchingTransactions = txVm.filterTransactionsInMemory(
      type: _selectedType,
      categories: _selectedCategories,
      paymentMethod: _selectedPaymentMethod,
      startDate: _startDate,
      endDate: _endDate,
      extraBorrowerSplits: borrowerSplits,
    );
    double matchingTotal = 0;
    for (final tx in matchingTransactions) {
      matchingTotal += (tx.type == 'income' ? tx.amount : -tx.amount);
    }

    final availableCategories = _selectedType == 'income'
        ? catVm.incomeCategories
        : _selectedType == 'expense'
        ? catVm.expenseCategories
        : {...catVm.expenseCategories, ...catVm.incomeCategories}.toList();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                ),
              ),

              // Title and Live Metrics Header
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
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
                        Icons.picture_as_pdf_rounded,
                        color: colorScheme.onPrimaryContainer,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Export Statement',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${matchingTransactions.length} transactions selected',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Net Pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (matchingTotal >= 0
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444))
                                .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              (matchingTotal >= 0
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFEF4444))
                                  .withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        CurrencyFormatter.formatSigned(
                          matchingTotal.abs(),
                          isIncome: matchingTotal >= 0,
                          trimZeroDecimals: true,
                        ),
                        style: TextStyle(
                          color: matchingTotal >= 0
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const Divider(height: 20),

              // Middle Scrollable Options
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Transaction Type Section
                      _buildSectionHeader('TRANSACTION TYPE'),
                      SegmentedButton<String?>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: null, label: Text('All')),
                          ButtonSegment(
                            value: 'expense',
                            label: Text('Expense'),
                          ),
                          ButtonSegment(value: 'income', label: Text('Income')),
                          ButtonSegment(value: 'split', label: Text('Split')),
                        ],
                        selected: {_selectedType},
                        onSelectionChanged: (Set<String?> newSelection) {
                          AppHaptics.selectionClick(context);
                          setState(() {
                            _selectedType = newSelection.first;
                            _selectedCategories.clear();
                          });
                        },
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: typeAccent.withValues(
                            alpha: isDark ? 0.22 : 0.14,
                          ),
                          selectedForegroundColor: typeAccent,
                          side: BorderSide(color: semantics.cardBorder),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Payment Method Section
                      _buildSectionHeader('PAYMENT METHOD'),
                      SegmentedButton<String?>(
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
                        selected: {_selectedPaymentMethod},
                        onSelectionChanged: (Set<String?> newSelection) {
                          AppHaptics.selectionClick(context);
                          setState(() {
                            _selectedPaymentMethod = newSelection.first;
                          });
                        },
                        style: SegmentedButton.styleFrom(
                          selectedBackgroundColor: methodAccent.withValues(
                            alpha: isDark ? 0.22 : 0.14,
                          ),
                          selectedForegroundColor: methodAccent,
                          side: BorderSide(color: semantics.cardBorder),
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Categories Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSectionHeader('CATEGORY'),
                          if (_selectedCategories.isNotEmpty)
                            GestureDetector(
                              onTap: () {
                                AppHaptics.selectionClick(context);
                                setState(() => _selectedCategories.clear());
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Text(
                                  'Clear (${_selectedCategories.length})',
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
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        child: Row(
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: const Text('All'),
                                visualDensity: VisualDensity.compact,
                                selected: _selectedCategories.isEmpty,
                                selectedColor: colorScheme.primary.withValues(
                                  alpha: 0.15,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 13,
                                  fontWeight: _selectedCategories.isEmpty
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: _selectedCategories.isEmpty
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                ),
                                onSelected: (_) {
                                  AppHaptics.selectionClick(context);
                                  setState(() => _selectedCategories.clear());
                                },
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                showCheckmark: false,
                              ),
                            ),
                            ...availableCategories.map((cat) {
                              final isSelected = _selectedCategories.contains(
                                cat,
                              );
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(cat),
                                  visualDensity: VisualDensity.compact,
                                  selected: isSelected,
                                  selectedColor: colorScheme.primary.withValues(
                                    alpha: 0.15,
                                  ),
                                  labelStyle: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.onSurfaceVariant,
                                  ),
                                  onSelected: (selected) {
                                    AppHaptics.selectionClick(context);
                                    setState(() {
                                      if (selected) {
                                        _selectedCategories.add(cat);
                                      } else {
                                        _selectedCategories.remove(cat);
                                      }
                                    });
                                  },
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(100),
                                  ),
                                  showCheckmark: false,
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Date Range Section (same UI & position as Filter Transactions)
                      _buildSectionHeader('DATE RANGE'),
                      DateRangeSelector(
                        startDate: _startDate,
                        endDate: _endDate,
                        onRangeChanged: (start, end) {
                          setState(() {
                            _datePreset = 'Custom';
                            _startDate = start;
                            _endDate = end;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          buildDateRangePickerField(
                            context: context,
                            label: 'Start Date',
                            selectedDate: _startDate,
                            onTap: _selectCustomDateRange,
                            onClear: () => setState(() {
                              _startDate = null;
                              _datePreset = 'Custom';
                            }),
                          ),
                          const SizedBox(width: 12),
                          buildDateRangePickerField(
                            context: context,
                            label: 'End Date',
                            selectedDate: _endDate,
                            onTap: _selectCustomDateRange,
                            onClear: () => setState(() {
                              _endDate = null;
                              _datePreset = 'Custom';
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),

              // Bottom Action Buttons: View, Share (Direct), Save
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // View PDF Button
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isGenerating
                            ? null
                            : () => _handleExport('view'),
                        icon: _isGenerating && _activeAction == 'view'
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.visibility_outlined, size: 20),
                        label: const Text(
                          'View PDF',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Direct Share PDF Button (Primary)
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _isGenerating
                            ? null
                            : () => _handleExport('share'),
                        icon: _isGenerating && _activeAction == 'share'
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.share_outlined, size: 20),
                        label: const Text(
                          'Share PDF',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Save to Storage Button (Secondary icon action)
                    IconButton.filledTonal(
                      tooltip: 'Save to Device Storage',
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _isGenerating
                          ? null
                          : () => _handleExport('save'),
                      icon: _isGenerating && _activeAction == 'save'
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.download_rounded, size: 22),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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

  OverlayEntry? _activeToastEntry;

  void _showStatusToast(
    BuildContext context, {
    required String message,
    required IconData icon,
    required bool isError,
    Duration duration = const Duration(seconds: 3),
  }) {
    _activeToastEntry?.remove();
    _activeToastEntry = null;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;
    // Position cleanly below typical AppBar height (top padding + ~56px)
    final topOffset = topPadding + 60.0;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => TopToastWidget(
        topOffset: topOffset,
        message: message,
        icon: icon,
        isError: isError,
        isDark: isDark,
        onDismiss: () {
          entry.remove();
          if (_activeToastEntry == entry) {
            _activeToastEntry = null;
          }
        },
      ),
    );

    _activeToastEntry = entry;
    overlay.insert(entry);

    Future.delayed(duration, () {
      if (entry.mounted) {
        entry.remove();
        if (_activeToastEntry == entry) {
          _activeToastEntry = null;
        }
      }
    });
  }

  @override
  void dispose() {
    _activeToastEntry?.remove();
    _activeToastEntry = null;
    super.dispose();
  }
}
