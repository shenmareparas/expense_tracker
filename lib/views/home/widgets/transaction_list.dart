import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../models/split_expense.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../viewmodels/split_viewmodel.dart';
import '../../../viewmodels/theme_viewmodel.dart';
import '../../../viewmodels/transaction_viewmodel.dart';
import '../../../views/split/add_split_page.dart';
import '../../../views/transaction/add_transaction_page.dart';
import '../../../widgets/confirm_dialog.dart';
import '../../../widgets/empty_state_view.dart';
import 'active_filter_chips.dart';
import 'home_summary_card.dart';
import 'transaction_tile.dart';

sealed class _FeedEntry {
  const _FeedEntry();
}

class _DateHeaderEntry extends _FeedEntry {
  final DateTime date;
  final String label;
  final double dailyNet;

  const _DateHeaderEntry({
    required this.date,
    required this.label,
    required this.dailyNet,
  });
}

class _TxEntry extends _FeedEntry {
  final TransactionModel transaction;
  final SplitExpenseModel? borrowerSplit;

  const _TxEntry({required this.transaction, this.borrowerSplit});
}

/// Displays the date-grouped list of transactions with live summary card,
/// active filter chips, and scroll-to-load-more pagination.
class TransactionListView extends StatefulWidget {
  final ScrollController? scrollController;
  final VoidCallback? onOpenSplitTab;
  final VoidCallback? onAddTransaction;

  const TransactionListView({
    super.key,
    this.scrollController,
    this.onOpenSplitTab,
    this.onAddTransaction,
  });

  @override
  State<TransactionListView> createState() => _TransactionListViewState();
}

class _TransactionListViewState extends State<TransactionListView> {
  late final ScrollController _scrollController;

  static final DateFormat _headerDateFormat = DateFormat('EEE, d MMM');
  static final DateFormat _headerDateYearFormat = DateFormat('d MMM yyyy');
  static final DateFormat _periodMonthFormat = DateFormat('d MMM');

  List<TransactionModel>? _cachedPersonalTxs;
  List<SplitExpenseModel>? _cachedSplitExpenses;
  int _cachedSplitCount = -1;
  String? _cachedFilterType;
  List<String>? _cachedFilterCategories;
  String? _cachedPaymentMethod;
  DateTime? _cachedStartDate;
  DateTime? _cachedEndDate;
  String? _cachedSearchQuery;

  List<_FeedEntry> _cachedFeedEntries = const [];
  double _cachedCashIncome = 0;
  double _cachedCashExpense = 0;
  int _cachedMergedCount = 0;

  void _ensureMemoizedFeed(
    TransactionViewModel viewModel,
    SplitViewModel splitViewModel,
  ) {
    final personalTxs = viewModel.filteredTransactions;
    final splits = splitViewModel.splitExpenses;
    if (identical(_cachedPersonalTxs, personalTxs) &&
        identical(_cachedSplitExpenses, splits) &&
        _cachedSplitCount == splits.length &&
        _cachedFilterType == viewModel.filterType &&
        identical(_cachedFilterCategories, viewModel.filterCategories) &&
        _cachedPaymentMethod == viewModel.filterPaymentMethod &&
        _cachedStartDate == viewModel.filterStartDate &&
        _cachedEndDate == viewModel.filterEndDate &&
        _cachedSearchQuery == viewModel.searchQuery) {
      return;
    }

    final borrowerSplitTxs = splitViewModel.getBorrowerSplitTransactions(
      type: viewModel.filterType,
      categories: viewModel.filterCategories,
      paymentMethod: viewModel.filterPaymentMethod,
      startDate: viewModel.filterStartDate,
      endDate: viewModel.filterEndDate,
      searchQuery: viewModel.searchQuery,
      existingTransactions: personalTxs,
    );

    final merged = <TransactionModel>[...personalTxs, ...borrowerSplitTxs]
      ..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));

    final splitById = <String, SplitExpenseModel>{
      for (final s in splits) s.id: s,
    };

    double cashIncome = 0;
    double cashExpense = 0;
    for (final t in personalTxs) {
      if (t.type == 'income') {
        cashIncome += t.amount;
      } else {
        cashExpense += t.amount;
      }
    }

    // Group by local calendar day.
    final grouped = <DateTime, List<TransactionModel>>{};
    for (final t in merged) {
      final local = t.transactionDate.toLocal();
      final dayKey = DateTime(local.year, local.month, local.day);
      grouped.putIfAbsent(dayKey, () => <TransactionModel>[]).add(t);
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    final entries = <_FeedEntry>[];
    final sortedDays = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final day in sortedDays) {
      final items = grouped[day]!;
      double dailyNet = 0;
      for (final t in items) {
        if (!t.id.startsWith('split_borrower_')) {
          dailyNet += t.type == 'income' ? t.amount : -t.amount;
        }
      }
      final label = day == today
          ? 'Today'
          : day == yesterday
          ? 'Yesterday'
          : day.year == now.year
          ? _headerDateFormat.format(day)
          : _headerDateYearFormat.format(day);

      entries.add(
        _DateHeaderEntry(date: day, label: label, dailyNet: dailyNet),
      );
      for (final t in items) {
        SplitExpenseModel? borrowerSplit;
        if (t.id.startsWith('split_borrower_')) {
          borrowerSplit = splitById[t.id.substring('split_borrower_'.length)];
        }
        entries.add(_TxEntry(transaction: t, borrowerSplit: borrowerSplit));
      }
    }

    _cachedPersonalTxs = personalTxs;
    _cachedSplitExpenses = splits;
    _cachedSplitCount = splits.length;
    _cachedFilterType = viewModel.filterType;
    _cachedFilterCategories = viewModel.filterCategories;
    _cachedPaymentMethod = viewModel.filterPaymentMethod;
    _cachedStartDate = viewModel.filterStartDate;
    _cachedEndDate = viewModel.filterEndDate;
    _cachedSearchQuery = viewModel.searchQuery;
    _cachedFeedEntries = entries;
    _cachedCashIncome = cashIncome;
    _cachedCashExpense = cashExpense;
    _cachedMergedCount = merged.length;
  }

  String _resolvePeriodLabel(TransactionViewModel vm) {
    final start = vm.filterStartDate;
    final end = vm.filterEndDate;
    if (start != null && end != null) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final sameEnd =
          end.year == today.year &&
          end.month == today.month &&
          end.day == today.day;
      if (sameEnd && start == today.subtract(const Duration(days: 6))) {
        return 'Cashflow · Last 7 Days';
      }
      if (sameEnd && start == today.subtract(const Duration(days: 29))) {
        return 'Cashflow · Last 30 Days';
      }
      if (sameEnd && start == DateTime(now.year, now.month, 1)) {
        return 'Cashflow · This Month';
      }
      if (sameEnd && start == DateTime(now.year, 1, 1)) {
        return 'Cashflow · This Year';
      }
      return '${_periodMonthFormat.format(start)} – ${_periodMonthFormat.format(end)}';
    }
    if (ActiveFilterChipsBar.hasActiveFilters(vm) ||
        vm.searchQuery.isNotEmpty) {
      return 'Cashflow · Filtered';
    }
    return 'Cashflow · All Time';
  }

  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      final viewModel = Provider.of<TransactionViewModel>(
        context,
        listen: false,
      );
      if (!viewModel.isLoadingMore && viewModel.hasMore) {
        viewModel.loadMoreTransactions();
      }
    }
  }

  Future<void> _openTransaction(
    BuildContext context,
    TransactionModel t,
    SplitExpenseModel? borrowerSplit,
    TransactionViewModel viewModel,
    SplitViewModel splitVM,
  ) async {
    AppHaptics.lightImpact(context);
    final isBorrowerSplit = t.id.startsWith('split_borrower_');

    if (isBorrowerSplit) {
      final matchingSplit = borrowerSplit;
      if (matchingSplit != null) {
        final isUserPayer = matchingSplit.payerId == splitVM.currentUserId;
        final partnerId = isUserPayer
            ? matchingSplit.borrowerId
            : matchingSplit.payerId;
        final partner = splitVM.resolvePartnerProfile(
          partnerId,
          fallbackName: isUserPayer
              ? matchingSplit.borrowerName
              : matchingSplit.payerName,
          fallbackEmail: isUserPayer
              ? matchingSplit.borrowerEmail
              : matchingSplit.payerEmail,
        );

        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddSplitPage(
              initialPartner: partner,
              splitExpense: matchingSplit,
            ),
          ),
        );
      }
      return;
    }

    if (t.description != null &&
        t.description!.toLowerCase().startsWith('split:')) {
      final splitDesc = SplitViewModel.extractSplitDescription(t.description!);
      final matchingSplit = splitVM.splitExpenses
          .cast<SplitExpenseModel?>()
          .firstWhere(
            (s) =>
                s != null &&
                (s.description.trim().toLowerCase() ==
                        splitDesc.toLowerCase() ||
                    (t.description?.toLowerCase().contains(
                          s.description.toLowerCase(),
                        ) ??
                        false)) &&
                (s.expenseDate.difference(t.transactionDate).inMinutes.abs() <
                        120 ||
                    (s.totalAmount - t.amount).abs() < 0.05),
            orElse: () => null,
          );

      if (matchingSplit != null) {
        final isUserPayer = matchingSplit.payerId == splitVM.currentUserId;
        final partnerId = isUserPayer
            ? matchingSplit.borrowerId
            : matchingSplit.payerId;
        final partner = splitVM.resolvePartnerProfile(
          partnerId,
          fallbackName: isUserPayer
              ? matchingSplit.borrowerName
              : matchingSplit.payerName,
          fallbackEmail: isUserPayer
              ? matchingSplit.borrowerEmail
              : matchingSplit.payerEmail,
        );

        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AddSplitPage(
              initialPartner: partner,
              splitExpense: matchingSplit,
            ),
          ),
        );
        return;
      }
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddTransactionPage(transaction: t),
      ),
    );
    if (result == true && context.mounted) {
      viewModel.loadTransactions();
      splitVM.loadSplitExpenses();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<TransactionViewModel, SplitViewModel>(
      builder: (context, viewModel, splitViewModel, child) {
        if (viewModel.isLoading && viewModel.transactions.isEmpty) {
          return const Center(child: LoadingIndicator());
        }

        if (viewModel.errorMessage != null && viewModel.transactions.isEmpty) {
          return EmptyStateView(
            icon: Icons.cloud_off_rounded,
            title: 'Couldn\'t load transactions',
            subtitle: viewModel.errorMessage!,
            actionLabel: 'Retry',
            actionIcon: Icons.refresh_rounded,
            onAction: () => viewModel.loadTransactions(forceRefresh: true),
          );
        }

        _ensureMemoizedFeed(viewModel, splitViewModel);
        final hasFilters =
            ActiveFilterChipsBar.hasActiveFilters(viewModel) ||
            viewModel.searchQuery.isNotEmpty;
        final isCashflowMinimized = context.select<ThemeViewModel, bool>(
          (vm) => vm.isCashflowCardMinimized,
        );
        void toggleCashflowMinimized() {
          AppHaptics.selectionClick(context);
          context.read<ThemeViewModel>().setCashflowCardMinimized(
            !isCashflowMinimized,
          );
        }

        return Column(
          children: [
            ActiveFilterChipsBar(viewModel: viewModel),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await viewModel.loadTransactions(forceRefresh: true);
                  await splitViewModel.loadSplitExpenses(forceRefresh: true);
                },
                child: _cachedFeedEntries.isEmpty
                    ? ListView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
                          HomeSummaryCard(
                            income: _cachedCashIncome,
                            expense: _cachedCashExpense,
                            transactionCount: _cachedMergedCount,
                            periodLabel: _resolvePeriodLabel(viewModel),
                            pendingSplitOwedToUser:
                                splitViewModel.totalOwedToUser,
                            pendingSplitUserOwes: splitViewModel.totalUserOwes,
                            onOpenSplitTab: widget.onOpenSplitTab,
                            isMinimized: isCashflowMinimized,
                            onToggleMinimized: toggleCashflowMinimized,
                          ),
                          const SizedBox(height: 24),
                          EmptyStateView(
                            icon: hasFilters
                                ? Icons.filter_list_off_rounded
                                : Icons.receipt_long_rounded,
                            title: hasFilters
                                ? 'No matching transactions'
                                : 'No transactions yet',
                            subtitle: hasFilters
                                ? 'Try adjusting your search or clearing active filters.'
                                : 'Start tracking your cashflow by adding your first expense or income.',
                            actionLabel: hasFilters
                                ? 'Clear Filters'
                                : 'Add Transaction',
                            actionIcon: hasFilters
                                ? Icons.close_rounded
                                : Icons.add_rounded,
                            onAction: hasFilters
                                ? () async {
                                    AppHaptics.selectionClick(context);
                                    viewModel.clearFilters();
                                    await viewModel.loadTransactions(
                                      forceRefresh: true,
                                    );
                                  }
                                : widget.onAddTransaction,
                          ),
                        ],
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        // +1 summary header +1 trailing footer/FAB clearance
                        itemCount: _cachedFeedEntries.length + 2,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: HomeSummaryCard(
                                income: _cachedCashIncome,
                                expense: _cachedCashExpense,
                                transactionCount: _cachedMergedCount,
                                periodLabel: _resolvePeriodLabel(viewModel),
                                pendingSplitOwedToUser:
                                    splitViewModel.totalOwedToUser,
                                pendingSplitUserOwes:
                                    splitViewModel.totalUserOwes,
                                onOpenSplitTab: widget.onOpenSplitTab,
                                isMinimized: isCashflowMinimized,
                                onToggleMinimized: toggleCashflowMinimized,
                              ),
                            );
                          }

                          final entryIndex = index - 1;
                          if (entryIndex == _cachedFeedEntries.length) {
                            if (viewModel.isLoadingMore) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Center(child: LoadingIndicator()),
                              );
                            }
                            return const SizedBox(
                              height: AppSpacing.fabClearance,
                            );
                          }

                          final entry = _cachedFeedEntries[entryIndex];
                          if (entry is _DateHeaderEntry) {
                            return _buildDateHeader(
                              context,
                              entry,
                              isFirstHeader: entryIndex == 0,
                            );
                          }

                          final txEntry = entry as _TxEntry;
                          return _buildDismissibleTile(
                            context,
                            txEntry.transaction,
                            txEntry.borrowerSplit,
                            viewModel,
                            splitViewModel,
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDateHeader(
    BuildContext context,
    _DateHeaderEntry entry, {
    required bool isFirstHeader,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final showSubtotal = entry.dailyNet.abs() >= 0.01;
    final isPositive = entry.dailyNet > 0;

    return Padding(
      padding: EdgeInsets.fromLTRB(4, isFirstHeader ? 6 : 16, 4, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            entry.label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurfaceVariant,
              letterSpacing: 0.2,
            ),
          ),
          if (showSubtotal)
            Text(
              CurrencyFormatter.formatSigned(
                entry.dailyNet.abs(),
                isIncome: isPositive,
                trimZeroDecimals: true,
              ),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: isPositive ? semantics.income : semantics.mutedText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDismissibleTile(
    BuildContext context,
    TransactionModel t,
    SplitExpenseModel? borrowerSplit,
    TransactionViewModel viewModel,
    SplitViewModel splitViewModel,
  ) {
    final isBorrowerSplit = t.id.startsWith('split_borrower_');
    final semantics = AppSemanticColors.of(context);

    return Dismissible(
      key: Key(t.id),
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(
          color: semantics.expense,
          borderRadius: AppRadii.lgBorder,
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => showAppConfirmDialog(
        context: context,
        title: isBorrowerSplit ? 'Delete Split Expense' : 'Delete Transaction',
        message: isBorrowerSplit
            ? 'Are you sure you want to delete this shared split expense? This action cannot be undone.'
            : 'Are you sure you want to delete this transaction? This action cannot be undone.',
        icon: Icons.delete_forever_rounded,
        confirmLabel: 'Delete',
        isDestructive: true,
      ),
      onDismissed: (_) async {
        final splitVM = context.read<SplitViewModel>();
        if (isBorrowerSplit) {
          final splitId = t.id.substring('split_borrower_'.length);
          await splitVM.deleteSplitExpense(splitId, transactionVM: viewModel);
        } else {
          await viewModel.deleteTransaction(t.id, splitVM: splitVM);
        }
      },
      child: TransactionTile(
        transaction: t,
        borrowerSplit: borrowerSplit,
        onTap: () => _openTransaction(
          context,
          t,
          borrowerSplit,
          viewModel,
          splitViewModel,
        ),
      ),
    );
  }
}
