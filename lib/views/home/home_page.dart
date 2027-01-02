import 'dart:async';

import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../utils/haptics.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/notification_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../viewmodels/update_viewmodel.dart';
import '../../views/analytics/analytics_page.dart';
import '../../views/settings/settings_page.dart';
import '../../views/settings/widgets/update_dialog.dart';
import '../../views/split/add_split_page.dart';
import '../../views/split/split_page.dart';
import '../../views/transaction/add_transaction_page.dart';
import 'widgets/active_filter_chips.dart';
import 'widgets/filter_bottom_sheet.dart';
import 'widgets/transaction_list.dart';

/// Main home shell with persistent tab state (`IndexedStack`), bottom navigation,
/// inline search, and context-aware FAB.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  bool _isSearching = false;
  StreamSubscription<String>? _notificationTapSub;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _transactionScrollController = ScrollController();
  final ScrollController _splitScrollController = ScrollController();
  final ScrollController _analyticsScrollController = ScrollController();
  final ScrollController _settingsScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final transactionVM = context.read<TransactionViewModel>();
      if (transactionVM.transactions.isEmpty) {
        transactionVM.loadTransactions();
      }

      final categoryVM = context.read<CategoryViewModel>();
      if (categoryVM.categories.isEmpty) {
        categoryVM.loadCategories();
      }

      final splitVM = context.read<SplitViewModel>();
      if (splitVM.splitExpenses.isEmpty) {
        splitVM.loadSplitExpenses();
      }
      splitVM.loadProfiles();
      splitVM.loadHiddenFriends();

      final notificationVM = context.read<NotificationViewModel>();
      _notificationTapSub = notificationVM.notificationTaps.listen((kind) {
        if (!mounted) return;
        if (kind == 'split') {
          setState(() => _selectedIndex = 1);
        } else if (kind == 'update') {
          showUpdateDialog(context);
        }
      });

      final updateVM = context.read<UpdateViewModel>();
      updateVM.checkForUpdates(manual: false).then((shouldPrompt) {
        if (shouldPrompt && mounted) {
          showUpdateDialog(context);
        }
      });
    });
  }

  @override
  void dispose() {
    _notificationTapSub?.cancel();
    _searchController.dispose();
    _transactionScrollController.dispose();
    _splitScrollController.dispose();
    _analyticsScrollController.dispose();
    _settingsScrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    final controller = switch (_selectedIndex) {
      0 => _transactionScrollController,
      1 => _splitScrollController,
      2 => _analyticsScrollController,
      3 => _settingsScrollController,
      _ => null,
    };

    if (controller != null && controller.hasClients) {
      controller.animateTo(
        0.0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onItemTapped(int index) {
    AppHaptics.selectionClick(context);
    if (_selectedIndex == index) {
      _scrollToTop();
      return;
    }
    setState(() {
      if (_selectedIndex == 0 && _isSearching) {
        _isSearching = false;
      }
      _selectedIndex = index;
    });
  }

  Future<void> _openAddTransaction() async {
    AppHaptics.lightImpact(context);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddTransactionPage()),
    );
  }

  Future<void> _openAddSplit() async {
    AppHaptics.lightImpact(context);
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AddSplitPage()),
    );
  }

  String get _appBarTitle => switch (_selectedIndex) {
    0 => 'Transactions',
    1 => 'Split Expenses',
    2 => 'Analytics',
    3 => 'Settings',
    _ => 'Expense Tracker',
  };

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        leading: _selectedIndex == 0
            ? (_isSearching
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      tooltip: 'Close search',
                      onPressed: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        setState(() {
                          _searchController.clear();
                          _isSearching = false;
                        });
                        context.read<TransactionViewModel>().setSearchQuery('');
                      },
                    )
                  : IconButton(
                      icon: const Icon(Icons.search_rounded),
                      tooltip: 'Search transactions',
                      onPressed: () {
                        AppHaptics.selectionClick(context);
                        setState(() {
                          _isSearching = true;
                        });
                      },
                    ))
            : null,
        title: (_selectedIndex == 0 && _isSearching)
            ? TextField(
                controller: _searchController,
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(
                  hintText: 'Search description, category, or amount...',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  filled: false,
                ),
                onChanged: (value) {
                  context.read<TransactionViewModel>().setSearchQuery(value);
                },
              )
            : GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _scrollToTop,
                child: Text(
                  _appBarTitle,
                  style: theme.textTheme.titleLargeEmphasized,
                ),
              ),
        actions: [
          if (_selectedIndex == 0 && _isSearching)
            IconButton(
              icon: const Icon(Icons.clear_rounded),
              tooltip: 'Clear search',
              onPressed: () {
                _searchController.clear();
                context.read<TransactionViewModel>().setSearchQuery('');
              },
            )
          else if (_selectedIndex == 0) ...[
            IconButton(
              tooltip: PrivacyMode.enabled ? 'Show amounts' : 'Hide amounts',
              icon: Icon(
                PrivacyMode.enabled
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => PrivacyMode.change(!PrivacyMode.enabled),
            ),
            Selector<TransactionViewModel, bool>(
              selector: (_, vm) => ActiveFilterChipsBar.hasActiveFilters(vm),
              builder: (context, hasFilters, _) {
                return IconButton(
                  tooltip: 'Filter transactions',
                  icon: Badge(
                    isLabelVisible: hasFilters,
                    smallSize: 8,
                    child: Icon(
                      Icons.filter_list_rounded,
                      color: hasFilters ? theme.colorScheme.primary : null,
                    ),
                  ),
                  onPressed: () {
                    AppHaptics.selectionClick(context);
                    showFilterBottomSheet(
                      context,
                      context.read<TransactionViewModel>(),
                    );
                  },
                );
              },
            ),
          ],
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          TransactionListView(
            scrollController: _transactionScrollController,
            onAddTransaction: _openAddTransaction,
          ),
          SplitPage(scrollController: _splitScrollController),
          AnalyticsPage(
            scrollController: _analyticsScrollController,
            isActive: _selectedIndex == 2,
          ),
          SettingsPage(scrollController: _settingsScrollController),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Transactions',
          ),
          NavigationDestination(
            icon: Icon(Icons.call_split_outlined),
            selectedIcon: Icon(Icons.call_split_rounded),
            label: 'Split',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline_rounded),
            selectedIcon: Icon(Icons.pie_chart_rounded),
            label: 'Analytics',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
      floatingActionButton: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: _selectedIndex == 0
            ? FloatingActionButton.extended(
                key: const ValueKey('add_transaction_fab'),
                onPressed: _openAddTransaction,
                icon: const Icon(Icons.add_rounded),
                label: const Text(
                  'Add',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              )
            : (_selectedIndex == 1
                  ? FloatingActionButton.extended(
                      key: const ValueKey('add_split_fab'),
                      onPressed: _openAddSplit,
                      icon: const Icon(Icons.group_add_rounded),
                      label: const Text(
                        'Split',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('empty_fab'))),
      ),
    );
  }
}
