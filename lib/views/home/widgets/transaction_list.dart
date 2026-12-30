import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../models/split_expense.dart';
import '../../../models/transaction.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/currency_formatter.dart';
import '../../../utils/haptics.dart';
import '../../../utils/split_text.dart';
import '../../../viewmodels/split_viewmodel.dart';
import '../../../viewmodels/theme_viewmodel.dart';
import '../../../viewmodels/transaction_viewmodel.dart';
import '../../../views/split/add_split_page.dart';
import '../../../views/transaction/add_transaction_page.dart';
import '../../../widgets/confirm_dialog.dart';
import '../../../widgets/empty_state_view.dart';
import '../../../widgets/expressive_refresh_indicator.dart';
import '../../../widgets/rounded_dismissible.dart';
import 'active_filter_chips.dart';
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

/// Displays the date-grouped list of transactions with active filter chips.
class TransactionListView extends StatefulWidget {
  final ScrollController? scrollController;
  final VoidCallback? onAddTransaction;

  const TransactionListView({
    super.key,
    this.scrollController,
    this.onAddTransaction,
  });

  @override
  State<TransactionListView> createState() => _TransactionListViewState();
}

class _TransactionListViewState extends State<TransactionListView> {
  late final ScrollController _scrollController;

  static final DateFormat _headerDateFormat = DateFormat('EEE, d MMM');
  static final DateFormat _headerDateYearFormat = DateFormat('d MMM yyyy');

  int _cachedTxVersion = -1;
  int _cachedSplitVersion = -1;
  String? _cachedFilterType;
  String? _cachedFilterCategoriesKey;
  String? _cachedPaymentMethod;
  DateTime? _cachedStartDate;
  DateTime? _cachedEndDate;
  String? _cachedSearchQuery;

  List<_FeedEntry> _cachedFeedEntries = const [];

  void _ensureMemoizedFeed(
    TransactionViewModel viewModel,
    SplitViewModel splitViewModel,
  ) {
    final categoriesKey = viewModel.filterCategories.join(',');
    if (_cachedTxVersion == viewModel.stateVersion &&
        _cachedSplitVersion == splitViewModel.stateVersion &&
        _cachedFilterType == viewModel.filterType &&
        _cachedFilterCategoriesKey == categoriesKey &&
        _cachedPaymentMethod == viewModel.filterPaymentMethod &&
        _cachedStartDate == viewModel.filterStartDate &&
        _cachedEndDate == viewModel.filterEndDate &&
        _cachedSearchQuery == viewModel.searchQuery) {
      return;
    }

    final personalTxs = viewModel.filteredTransactions;
    final splits = splitViewModel.splitExpenses;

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
      final dailyNet = splitViewModel.calculateNetAmountForTransactions(items);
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

    _cachedTxVersion = viewModel.stateVersion;
    _cachedSplitVersion = splitViewModel.stateVersion;
    _cachedFilterType = viewModel.filterType;
    _cachedFilterCategoriesKey = categoriesKey;
    _cachedPaymentMethod = viewModel.filterPaymentMethod;
    _cachedStartDate = viewModel.filterStartDate;
    _cachedEndDate = viewModel.filterEndDate;
    _cachedSearchQuery = viewModel.searchQuery;
    _cachedFeedEntries = entries;
  }

  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
  }

  @override
  void dispose() {
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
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

    if (t.isPayerSplit && SplitText.isExplicitSplitDescription(t.description)) {
      final splitDesc = SplitText.extractDescription(t.description!);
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

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AddTransactionPage(transaction: t),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    return Selector2<
      TransactionViewModel,
      SplitViewModel,
      ({int txVersion, int splitVersion, bool isLoading, String? errorMessage})
    >(
      selector: (_, txVm, splitVm) => (
        txVersion: txVm.stateVersion,
        splitVersion: splitVm.stateVersion,
        isLoading: txVm.isLoading,
        errorMessage: txVm.errorMessage,
      ),
      builder: (context, _, _) {
        final viewModel = context.read<TransactionViewModel>();
        final splitViewModel = context.read<SplitViewModel>();
        final swipeGesturesEnabled = context.select<ThemeViewModel, bool>(
          (vm) => vm.swipeGesturesEnabled,
        );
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

        return Column(
          children: [
            ActiveFilterChipsBar(viewModel: viewModel),
            Expanded(
              child: ExpressiveRefreshIndicator(
                onRefresh: () => Future.wait([
                  viewModel.loadTransactions(forceRefresh: true),
                  splitViewModel.loadSplitExpenses(forceRefresh: true),
                ]),
                child: _cachedFeedEntries.isEmpty
                    ? ListView(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        children: [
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
                        // +1 trailing footer/FAB clearance
                        itemCount: _cachedFeedEntries.length + 1,
                        itemBuilder: (context, index) {
                          if (index == _cachedFeedEntries.length) {
                            return const SizedBox(
                              height: AppSpacing.fabClearance,
                            );
                          }

                          final entry = _cachedFeedEntries[index];
                          if (entry is _DateHeaderEntry) {
                            return _buildDateHeader(
                              context,
                              entry,
                              isFirstHeader: index == 0,
                            );
                          }

                          final txEntry = entry as _TxEntry;
                          return _buildDismissibleTile(
                            context,
                            txEntry.transaction,
                            txEntry.borrowerSplit,
                            viewModel,
                            splitViewModel,
                            swipeGesturesEnabled: swipeGesturesEnabled,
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
    SplitViewModel splitViewModel, {
    required bool swipeGesturesEnabled,
  }) {
    final isBorrowerSplit = t.isBorrowerSplit;
    final isPayerSplit = t.isPayerSplit;
    final isSettled = isBorrowerSplit && borrowerSplit?.status == 'settled';
    final semantics = AppSemanticColors.of(context);
    final theme = Theme.of(context);

    final Color? swipeRightColor;
    final IconData? swipeRightIcon;
    final Future<void> Function()? onSwipeRight;

    if (isBorrowerSplit && borrowerSplit != null) {
      swipeRightColor = isSettled ? semantics.warning : semantics.income;
      swipeRightIcon = isSettled
          ? Icons.undo_rounded
          : Icons.check_circle_outline_rounded;
      onSwipeRight = () async {
        final confirm = await showAppConfirmDialog(
          context: context,
          title: isSettled ? 'Mark as Pending?' : 'Mark as Settled?',
          message: isSettled
              ? 'Revert "${borrowerSplit.description}" back to pending?'
              : 'Mark "${borrowerSplit.description}" as settled?',
          icon: isSettled
              ? Icons.undo_rounded
              : Icons.check_circle_outline_rounded,
          accentColor: isSettled ? semantics.warning : semantics.income,
          confirmLabel: isSettled ? 'Mark Pending' : 'Mark Settled',
        );
        if (!confirm || !context.mounted) return;
        final splitVM = context.read<SplitViewModel>();
        await splitVM.toggleSettled(borrowerSplit, transactionVM: viewModel);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isSettled
                    ? 'Marked "${borrowerSplit.description}" as pending'
                    : 'Marked "${borrowerSplit.description}" as settled',
              ),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      };
    } else if (!isPayerSplit && !isBorrowerSplit) {
      swipeRightColor = theme.colorScheme.primary;
      swipeRightIcon = Icons.copy_rounded;
      onSwipeRight = () async {
        final label =
            (t.description != null && t.description!.trim().isNotEmpty)
            ? t.description!.trim()
            : t.category;
        final confirm = await showAppConfirmDialog(
          context: context,
          title: 'Duplicate Transaction?',
          message:
              'Create a copy of "$label" for today (${CurrencyFormatter.format(t.amount, trimZeroDecimals: true)})?',
          icon: Icons.copy_rounded,
          accentColor: theme.colorScheme.primary,
          confirmLabel: 'Duplicate',
        );
        if (!confirm || !context.mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        final created = await viewModel.duplicateTransactionForToday(t);
        if (!context.mounted) return;
        if (created != null) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('Duplicated "$label" for today'),
              action: SnackBarAction(
                label: 'UNDO',
                onPressed: () {
                  viewModel.deleteTransaction(created.id);
                },
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        } else if (viewModel.errorMessage != null) {
          messenger.showSnackBar(
            SnackBar(content: Text(viewModel.errorMessage!)),
          );
        }
      };
    } else {
      swipeRightColor = null;
      swipeRightIcon = null;
      onSwipeRight = null;
    }

    return RoundedDismissible(
      key: Key('rd_${t.id}'),
      itemKey: Key(t.id),
      enabled:
          swipeGesturesEnabled &&
          (!isBorrowerSplit ||
              borrowerSplit?.canManage(splitViewModel.currentUserId) == true),
      backgroundColor: semantics.expense,
      startToEndBackgroundColor: swipeRightColor,
      startToEndIcon: swipeRightIcon,
      onSwipeRight: onSwipeRight,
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
        margin: EdgeInsets.zero,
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
