import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../models/transaction.dart';
import '../../theme/app_tokens.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/theme_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/expressive_refresh_indicator.dart';
import 'widgets/analytics_category_breakdown.dart';
import 'widgets/analytics_charts.dart';
import 'widgets/analytics_hero_card.dart';
import 'widgets/analytics_insights_grid.dart';

class AnalyticsPage extends StatefulWidget {
  final ScrollController? scrollController;
  final bool isActive;
  const AnalyticsPage({super.key, this.scrollController, this.isActive = true});

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  String _selectedTimePeriod = '7days';
  String _selectedType = 'expense';
  String _selectedChartType = 'trend';
  final List<String> _selectedCategoryFilters = [];
  String _selectedCardView = 'expense';

  bool _areListsEqual(List<String>? a, List<String>? b) {
    if (a == null && b == null) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // Memoization cache
  int _memoizedTxVersion = -1;
  int _memoizedSplitVersion = -1;
  DateTime? _memoizedTransformStartDate;
  DateTime? _memoizedTransformEndDate;
  List<TransactionModel> _transformedTransactions = [];
  List<TransactionModel>? _memoizedTransactions;
  List<CategoryModel>? _memoizedCategories;
  String? _memoizedSelectedType;
  String? _memoizedSelectedCardView;
  List<String>? _memoizedSelectedCategoryFilters;
  String? _memoizedSelectedTimePeriod;
  DateTime? _memoizedStartDate;
  DateTime? _memoizedEndDate;

  double _filteredIncome = 0;
  double _filteredExpense = 0;
  double _filteredNetBalance = 0;
  List<String> _allCategoryNames = [];
  List<TransactionModel> _filteredTransactions = [];
  List<MapEntry<String, double>> _sortedCategories = [];
  double _currentTotal = 0;
  List<MapEntry<DateTime, double>> _dailyData = [];
  List<MapEntry<String, double>> _sortedOverallCategories = [];

  static const List<Color> _chartColors = [
    Color(0xFF6366F1),
    Color(0xFFEF4444),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
    Color(0xFF14B8A6),
    Color(0xFFEC4899),
    Color(0xFF3B82F6),
    Color(0xFFF97316),
    Color(0xFF06B6D4),
  ];

  @override
  void initState() {
    super.initState();
    final themeVM = Provider.of<ThemeViewModel>(context, listen: false);
    _selectedCardView = themeVM.defaultAnalyticsTab;
    if (_selectedCardView == 'income') {
      _selectedType = 'income';
    } else if (_selectedCardView == 'expense') {
      _selectedType = 'expense';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.isActive) {
        _applyFiltersSilently(_selectedTimePeriod);
      }
    });
  }

  @override
  void didUpdateWidget(covariant AnalyticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isActive && widget.isActive) {
      final vm = Provider.of<TransactionViewModel>(context, listen: false);
      if (!vm.hasAnalyticsSnapshot &&
          !vm.isLoadingAnalytics &&
          _selectedTimePeriod != 'custom') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !widget.isActive) return;
          _applyFiltersSilently(_selectedTimePeriod);
        });
      }
    }
  }

  void _applyFiltersSilently(String period) {
    if (period == 'custom') return;

    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

    final startDate = switch (period) {
      '7days' => startOfToday.subtract(const Duration(days: 6)),
      '30days' => startOfToday.subtract(const Duration(days: 29)),
      'month' => DateTime(now.year, now.month, 1),
      'year' => DateTime(now.year, 1, 1),
      _ => startOfToday.subtract(const Duration(days: 6)),
    };

    final vm = context.read<TransactionViewModel>();
    vm.loadAnalyticsSnapshot(startDate: startDate, endDate: endOfToday);
  }

  Future<void> _refreshAnalyticsSnapshot(String period) async {
    if (period == 'custom') return;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    final startDate = switch (period) {
      '7days' => startOfToday.subtract(const Duration(days: 6)),
      '30days' => startOfToday.subtract(const Duration(days: 29)),
      'month' => DateTime(now.year, now.month, 1),
      'year' => DateTime(now.year, 1, 1),
      _ => startOfToday.subtract(const Duration(days: 6)),
    };
    await context.read<TransactionViewModel>().loadAnalyticsSnapshot(
      startDate: startDate,
      endDate: endOfToday,
      forceRefresh: true,
    );
  }

  void _changeTimePeriod(String period) {
    AppHaptics.selectionClick(context);
    setState(() {
      _selectedTimePeriod = period;
      _selectedCategoryFilters.clear();
    });
    _applyFiltersSilently(period);
  }

  Future<void> _selectCustomDateRange() async {
    AppHaptics.selectionClick(context);
    final vm = Provider.of<TransactionViewModel>(context, listen: false);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialRange = DateTimeRange(
      start:
          vm.analyticsStartDate != null &&
              !vm.analyticsStartDate!.isAfter(today)
          ? vm.analyticsStartDate!
          : today.subtract(const Duration(days: 7)),
      end: vm.analyticsEndDate != null && !vm.analyticsEndDate!.isAfter(today)
          ? vm.analyticsEndDate!
          : today,
    );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: today,
      initialDateRange: initialRange,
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
      setState(() {
        _selectedTimePeriod = 'custom';
        _selectedCategoryFilters.clear();
      });
      final customEndDate = DateTime(
        picked.end.year,
        picked.end.month,
        picked.end.day,
        23,
        59,
        59,
        999,
      );
      vm.loadAnalyticsSnapshot(startDate: picked.start, endDate: customEndDate);
    }
  }

  List<MapEntry<DateTime, double>> _getDailyData(
    List<TransactionModel> transactions,
    String type,
    String period,
    DateTime? customStart,
    DateTime? customEnd,
  ) {
    final now = DateTime.now();
    DateTime endDate = DateTime(now.year, now.month, now.day);
    DateTime startDate;

    if (period == 'custom' && customStart != null && customEnd != null) {
      startDate = DateTime(
        customStart.year,
        customStart.month,
        customStart.day,
      );
      endDate = DateTime(customEnd.year, customEnd.month, customEnd.day);
    } else {
      startDate = switch (period) {
        '7days' => endDate.subtract(const Duration(days: 6)),
        '30days' => endDate.subtract(const Duration(days: 29)),
        'month' => DateTime(now.year, now.month, 1),
        'year' => DateTime(now.year, 1, 1),
        _ => endDate.subtract(const Duration(days: 6)),
      };
    }

    final dailyMap = <DateTime, double>{};
    final totalDays = endDate.difference(startDate).inDays;
    final useMonthly = period == 'year' || totalDays > 65;

    if (useMonthly) {
      DateTime cur = DateTime(startDate.year, startDate.month, 1);
      final target = DateTime(endDate.year, endDate.month, 1);
      while (!cur.isAfter(target)) {
        dailyMap[cur] = 0.0;
        cur = DateTime(cur.year, cur.month + 1, 1);
      }
      for (final t in transactions) {
        if (type == 'net' || t.type == type) {
          final local = t.transactionDate.toLocal();
          final key = DateTime(local.year, local.month, 1);
          if (dailyMap.containsKey(key)) {
            final value = type == 'net'
                ? (t.type == 'income' ? t.amount : -t.amount)
                : t.amount;
            dailyMap[key] = dailyMap[key]! + value;
          }
        }
      }
    } else {
      DateTime cur = startDate;
      while (!cur.isAfter(endDate)) {
        dailyMap[DateTime(cur.year, cur.month, cur.day)] = 0.0;
        cur = cur.add(const Duration(days: 1));
      }
      for (final t in transactions) {
        if (type == 'net' || t.type == type) {
          final local = t.transactionDate.toLocal();
          final key = DateTime(local.year, local.month, local.day);
          if (dailyMap.containsKey(key)) {
            final value = type == 'net'
                ? (t.type == 'income' ? t.amount : -t.amount)
                : t.amount;
            dailyMap[key] = dailyMap[key]! + value;
          }
        }
      }
    }

    return dailyMap.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  Map<String, double> _getCategoriesData(
    List<TransactionModel> transactions,
    String type,
  ) {
    final map = <String, double>{};
    for (final t in transactions) {
      if (t.type == type) {
        map[t.category] = (map[t.category] ?? 0.0) + t.amount;
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final tabOrder = context.select<ThemeViewModel, List<String>>(
      (vm) => vm.analyticsTabOrder,
    );

    if (!widget.isActive) {
      return const SizedBox.shrink();
    }
    return Consumer3<TransactionViewModel, CategoryViewModel, SplitViewModel>(
      builder: (context, viewModel, categoryViewModel, splitViewModel, child) {
        final rawTransactions = viewModel.analyticsTransactions;
        if (widget.isActive &&
            !viewModel.hasAnalyticsSnapshot &&
            !viewModel.isLoadingAnalytics &&
            viewModel.errorMessage == null &&
            _selectedTimePeriod != 'custom') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !widget.isActive) return;
            _applyFiltersSilently(_selectedTimePeriod);
          });
        }
        if (_memoizedTxVersion != viewModel.stateVersion ||
            _memoizedSplitVersion != splitViewModel.stateVersion ||
            _memoizedTransformStartDate != viewModel.analyticsStartDate ||
            _memoizedTransformEndDate != viewModel.analyticsEndDate) {
          _memoizedTxVersion = viewModel.stateVersion;
          _memoizedSplitVersion = splitViewModel.stateVersion;
          _memoizedTransformStartDate = viewModel.analyticsStartDate;
          _memoizedTransformEndDate = viewModel.analyticsEndDate;
          _transformedTransactions = splitViewModel
              .transformTransactionsForAnalytics(
                rawTransactions,
                startDate: viewModel.analyticsStartDate,
                endDate: viewModel.analyticsEndDate,
              );
        }
        final transactions = _transformedTransactions;

        if ((viewModel.isLoading ||
                (viewModel.isLoadingAnalytics &&
                    !viewModel.hasAnalyticsSnapshot)) &&
            transactions.isEmpty) {
          return const Center(child: LoadingIndicator());
        }

        if (viewModel.errorMessage != null && transactions.isEmpty) {
          return EmptyStateView(
            icon: Icons.cloud_off_rounded,
            title: 'Couldn\'t load analytics',
            subtitle: viewModel.errorMessage!,
            actionLabel: 'Retry',
            actionIcon: Icons.refresh_rounded,
            onAction: () => _applyFiltersSilently(_selectedTimePeriod),
          );
        }

        final shouldRecompute =
            _memoizedTransactions != transactions ||
            _memoizedCategories != categoryViewModel.categories ||
            _memoizedSelectedType != _selectedType ||
            _memoizedSelectedCardView != _selectedCardView ||
            !_areListsEqual(
              _memoizedSelectedCategoryFilters,
              _selectedCategoryFilters,
            ) ||
            _memoizedSelectedTimePeriod != _selectedTimePeriod ||
            _memoizedStartDate != viewModel.analyticsStartDate ||
            _memoizedEndDate != viewModel.analyticsEndDate;

        if (shouldRecompute) {
          _memoizedTransactions = transactions;
          _memoizedCategories = categoryViewModel.categories;
          _memoizedSelectedType = _selectedType;
          _memoizedSelectedCardView = _selectedCardView;
          _memoizedSelectedCategoryFilters = List.from(
            _selectedCategoryFilters,
          );
          _memoizedSelectedTimePeriod = _selectedTimePeriod;
          _memoizedStartDate = viewModel.analyticsStartDate;
          _memoizedEndDate = viewModel.analyticsEndDate;

          _allCategoryNames = _selectedType == 'income'
              ? List.from(categoryViewModel.incomeCategories)
              : List.from(categoryViewModel.expenseCategories);
          if (_allCategoryNames.isEmpty) {
            _allCategoryNames =
                transactions
                    .where((t) => t.type == _selectedType)
                    .map((t) => t.category)
                    .toSet()
                    .toList()
                  ..sort();
          }

          _filteredTransactions = _selectedCategoryFilters.isEmpty
              ? transactions
              : transactions
                    .where((t) => _selectedCategoryFilters.contains(t.category))
                    .toList();

          _filteredIncome = 0;
          _filteredExpense = 0;
          for (final t in _filteredTransactions) {
            if (t.type == 'income') {
              _filteredIncome += t.amount;
            } else {
              _filteredExpense += t.amount;
            }
          }
          _filteredNetBalance = _filteredIncome - _filteredExpense;

          final categoriesMap = _getCategoriesData(
            _filteredTransactions,
            _selectedType,
          );
          _sortedCategories = categoriesMap.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          _currentTotal = categoriesMap.values.fold(0.0, (s, v) => s + v);

          _dailyData = _getDailyData(
            _filteredTransactions,
            _selectedCardView == 'net' ? 'net' : _selectedType,
            _selectedTimePeriod,
            viewModel.analyticsStartDate,
            viewModel.analyticsEndDate,
          );

          final overallMap = _getCategoriesData(transactions, _selectedType);
          _sortedOverallCategories = overallMap.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
        }

        final overallTypeTotal = _sortedOverallCategories.fold(
          0.0,
          (sum, e) => sum + e.value,
        );

        final start =
            viewModel.analyticsStartDate ??
            viewModel.filterStartDate ??
            DateTime.now().subtract(const Duration(days: 7));
        final end =
            viewModel.analyticsEndDate ??
            viewModel.filterEndDate ??
            DateTime.now();
        final isMonthly =
            _selectedTimePeriod == 'year' || end.difference(start).inDays > 65;

        return ExpressiveRefreshIndicator(
          onRefresh: () async {
            await Future.wait([
              viewModel.loadTransactions(forceRefresh: true),
              categoryViewModel.loadCategories(forceRefresh: true),
              splitViewModel.loadSplitExpenses(forceRefresh: true),
            ]);
            await _refreshAnalyticsSnapshot(_selectedTimePeriod);
          },
          child: ListView(
            controller: widget.scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              _buildTimePeriodSelector(theme),
              if (_selectedTimePeriod == 'custom' &&
                  viewModel.analyticsStartDate != null &&
                  viewModel.analyticsEndDate != null) ...[
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.08),
                      borderRadius: AppRadii.pillBorder,
                    ),
                    child: Text(
                      '${DateFormat('yMMMd').format(viewModel.analyticsStartDate!)} – ${DateFormat('yMMMd').format(viewModel.analyticsEndDate!)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _buildCategoryChipsRow(theme, _allCategoryNames),
              const SizedBox(height: 16),

              AnalyticsHeroCard(
                selectedCardView: _selectedCardView,
                tabOrder: tabOrder,
                income: _filteredIncome,
                expense: _filteredExpense,
                balance: _filteredNetBalance,
                transactions: _filteredTransactions,
                onTabSelected: (viewType) {
                  setState(() {
                    _selectedCardView = viewType;
                    if (viewType == 'income') {
                      _selectedType = 'income';
                      _selectedCategoryFilters.clear();
                    } else if (viewType == 'expense') {
                      _selectedType = 'expense';
                      _selectedCategoryFilters.clear();
                    }
                  });
                },
              ),
              const SizedBox(height: 18),

              _buildChartCard(context, semantics, isMonthly: isMonthly),
              const SizedBox(height: 22),

              if (_currentTotal > 0) ...[
                AnalyticsInsightsGrid(
                  selectedType: _selectedType,
                  selectedCategoryFilters: _selectedCategoryFilters,
                  dailyData: _dailyData,
                  categories: _sortedCategories,
                  transactions: _filteredTransactions,
                  total: _currentTotal,
                  totalIncome: _filteredIncome,
                  totalExpense: _filteredExpense,
                ),
                const SizedBox(height: 22),
                AnalyticsCategoryBreakdown(
                  categories: _sortedOverallCategories,
                  overallTotal: overallTypeTotal,
                  selectedCategoryFilters: _selectedCategoryFilters,
                  isIncome: _selectedType == 'income',
                  onToggleCategory: (category) {
                    setState(() {
                      if (_selectedCategoryFilters.contains(category)) {
                        _selectedCategoryFilters.remove(category);
                      } else {
                        _selectedCategoryFilters.add(category);
                      }
                    });
                  },
                  onClearFilters: () {
                    setState(() => _selectedCategoryFilters.clear());
                  },
                ),
              ] else
                EmptyStateView(
                  icon: Icons.insights_outlined,
                  title: 'No transactions found',
                  subtitle: _selectedCategoryFilters.isEmpty
                      ? 'Try changing the time frame or adding new transactions.'
                      : 'No data for the selected categories in this period.',
                  actionLabel: _selectedCategoryFilters.isNotEmpty
                      ? 'Clear Category Filter'
                      : null,
                  actionIcon: Icons.close_rounded,
                  onAction: _selectedCategoryFilters.isNotEmpty
                      ? () => setState(() => _selectedCategoryFilters.clear())
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTimePeriodSelector(ThemeData theme) {
    const periods = [
      ('7days', '7D'),
      ('30days', '30D'),
      ('month', 'Month'),
      ('year', 'Year'),
      ('custom', 'Custom'),
    ];

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.48,
        ),
        borderRadius: AppRadii.mdBorder,
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: periods.map((p) {
          final isSelected = _selectedTimePeriod == p.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (p.$1 == 'custom') {
                  _selectCustomDateRange();
                } else {
                  _changeTimePeriod(p.$1);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: isSelected
                      ? theme.colorScheme.surface
                      : Colors.transparent,
                  borderRadius: AppRadii.smBorder,
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  p.$2,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryChipsRow(ThemeData theme, List<String> categories) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: _selectedCategoryFilters.isEmpty,
              showCheckmark: false,
              shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
              onSelected: (_) {
                AppHaptics.selectionClick(context);
                setState(() => _selectedCategoryFilters.clear());
              },
            ),
          ),
          ...categories.map((category) {
            final isSelected = _selectedCategoryFilters.contains(category);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category),
                selected: isSelected,
                showCheckmark: false,
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadii.pillBorder,
                ),
                onSelected: (selected) {
                  AppHaptics.selectionClick(context);
                  setState(() {
                    if (selected) {
                      _selectedCategoryFilters.add(category);
                    } else {
                      _selectedCategoryFilters.remove(category);
                    }
                  });
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildChartCard(
    BuildContext context,
    AppSemanticColors semantics, {
    required bool isMonthly,
  }) {
    final theme = Theme.of(context);
    final isNetView = _selectedCardView == 'net';
    final titleText = isNetView
        ? 'Net Cashflow'
        : _selectedType == 'expense'
        ? 'Expense Trend'
        : 'Income Trend';

    final subtitleText = isNetView
        ? 'Net: ${CurrencyFormatter.format(_filteredNetBalance, trimZeroDecimals: true)}'
        : _selectedCategoryFilters.isEmpty
        ? 'Total: ${CurrencyFormatter.format(_currentTotal, trimZeroDecimals: true)}'
        : _selectedCategoryFilters.length == 1
        ? _selectedCategoryFilters.first
        : '${_selectedCategoryFilters.length} Categories';

    final hasData = isNetView
        ? (_filteredIncome > 0 || _filteredExpense > 0)
        : _currentTotal > 0;

    return RepaintBoundary(
      child: Card(
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.xlBorder,
          side: BorderSide(color: semantics.cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titleText,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitleText,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  // Clean Trend / Donut segmented toggle
                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.45),
                      borderRadius: AppRadii.smBorder,
                    ),
                    padding: const EdgeInsets.all(3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _chartModeBtn(
                          icon: Icons.bar_chart_rounded,
                          selected: _selectedChartType == 'trend',
                          tooltip: 'Bar chart',
                          onTap: () {
                            AppHaptics.selectionClick(context);
                            setState(() => _selectedChartType = 'trend');
                          },
                        ),
                        _chartModeBtn(
                          icon: Icons.pie_chart_rounded,
                          selected: _selectedChartType == 'pie',
                          tooltip: 'Donut chart',
                          onTap: () {
                            AppHaptics.selectionClick(context);
                            setState(() => _selectedChartType = 'pie');
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (!hasData)
                const SizedBox(
                  height: 200,
                  child: Center(
                    child: Text(
                      'No data available for this selection',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else if (_selectedChartType == 'pie')
                AnalyticsPieChart(
                  total: isNetView
                      ? (_filteredIncome + _filteredExpense)
                      : _currentTotal,
                  categories: isNetView
                      ? [
                          MapEntry('Income', _filteredIncome),
                          MapEntry('Expense', _filteredExpense),
                        ]
                      : _sortedCategories,
                  chartColors: _chartColors,
                )
              else
                AnalyticsBarChart(
                  dailyData: _dailyData,
                  isMonthlyFormatted: isMonthly,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chartModeBtn({
    required IconData icon,
    required bool selected,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
