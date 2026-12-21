import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../theme/app_tokens.dart';
import '../../utils/avatar_colors.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/summary_hero_card.dart';
import 'user_split_detail_page.dart';

enum _BalanceFilter { all, owedToYou, youOwe }

/// Overview tab displaying overall split balance, interactive filter cards,
/// search, and grouped Friends list.
class SplitPage extends StatefulWidget {
  final ScrollController? scrollController;
  const SplitPage({super.key, this.scrollController});

  @override
  State<SplitPage> createState() => _SplitPageState();
}

class _SplitPageState extends State<SplitPage> {
  late final ScrollController _scrollController;
  final TextEditingController _searchController = TextEditingController();
  bool _showHiddenFriends = false;
  String _searchQuery = '';
  _BalanceFilter _balanceFilter = _BalanceFilter.all;

  @override
  void initState() {
    super.initState();
    _scrollController = widget.scrollController ?? ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final splitVM = Provider.of<SplitViewModel>(context, listen: false);
      splitVM.loadSplitExpenses();
      splitVM.loadProfiles();
      splitVM.loadHiddenFriends();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.scrollController == null) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  bool _matchesFilter(ProfileModel partner, SplitViewModel splitVM) {
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.trim().toLowerCase();
      if (!partner.displayName.toLowerCase().contains(q) &&
          !partner.email.toLowerCase().contains(q)) {
        return false;
      }
    }
    final net = splitVM.getPartnerBalance(partner.id).net;
    return switch (_balanceFilter) {
      _BalanceFilter.all => true,
      _BalanceFilter.owedToYou => net > 0.005,
      _BalanceFilter.youOwe => net < -0.005,
    };
  }

  void _toggleBalanceFilter(_BalanceFilter filter) {
    AppHaptics.selectionClick(context);
    setState(() {
      _balanceFilter = _balanceFilter == filter ? _BalanceFilter.all : filter;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Consumer<SplitViewModel>(
      builder: (context, splitVM, child) {
        if (splitVM.isLoading && splitVM.splitExpenses.isEmpty) {
          return const Center(child: LoadingIndicator());
        }

        final partnerProfiles = splitVM.orderedPartnerProfiles;
        final allVisible = partnerProfiles
            .where((p) => !splitVM.isFriendHidden(p.id))
            .toList();
        final hiddenPartners = partnerProfiles
            .where((p) => splitVM.isFriendHidden(p.id))
            .toList();

        final visiblePartners = allVisible
            .where((p) => _matchesFilter(p, splitVM))
            .toList();
        final activePartners = visiblePartners
            .where((p) => splitVM.getPartnerBalance(p.id).net.abs() > 0.005)
            .toList()
          ..sort((a, b) {
            final balA = splitVM.getPartnerBalance(a.id);
            final balB = splitVM.getPartnerBalance(b.id);
            final netCmp = balB.net.compareTo(balA.net);
            if (netCmp != 0) return netCmp;
            final dateA = balA.latestExpenseDate;
            final dateB = balB.latestExpenseDate;
            if (dateA != null && dateB != null) {
              final dateCmp = dateB.compareTo(dateA);
              if (dateCmp != 0) return dateCmp;
            }
            return a.displayName.toLowerCase().compareTo(
              b.displayName.toLowerCase(),
            );
          });
        final settledPartners = visiblePartners
            .where((p) => splitVM.getPartnerBalance(p.id).net.abs() <= 0.005)
            .toList();

        final showSearch = allVisible.length > 4 || _searchQuery.isNotEmpty;

        return RefreshIndicator(
          onRefresh: () async {
            await splitVM.loadSplitExpenses(forceRefresh: true);
            await splitVM.loadProfiles(forceRefresh: true);
            await splitVM.loadHiddenFriends();
          },
          child: ListView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              16,
              12,
              16,
              AppSpacing.fabClearance,
            ),
            children: [
              _buildSummaryCard(context, splitVM),
              const SizedBox(height: 20),

              // Friends Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        'Friends',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '(${visiblePartners.length})',
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddFriendDialog(context, splitVM),
                    icon: const Icon(Icons.person_add_outlined, size: 17),
                    label: const Text('Add Friend'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),

              if (showSearch) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search friends...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.45,
                          ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadii.mdBorder,
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],

              if (_balanceFilter != _BalanceFilter.all) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text(
                      _balanceFilter == _BalanceFilter.owedToYou
                          ? 'Showing: Owes you'
                          : 'Showing: You owe',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onDeleted: () => _toggleBalanceFilter(_balanceFilter),
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadii.pillBorder,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),

              if (allVisible.isEmpty && hiddenPartners.isEmpty)
                EmptyStateView(
                  icon: Icons.group_add_outlined,
                  title: 'No friends yet',
                  subtitle:
                      'Add friends to split dinners, trips, and everyday bills — even if they aren\'t on the app.',
                  actionLabel: 'Add Friend',
                  actionIcon: Icons.person_add_rounded,
                  onAction: () => _showAddFriendDialog(context, splitVM),
                )
              else if (visiblePartners.isEmpty)
                EmptyStateView(
                  icon: _searchQuery.isNotEmpty
                      ? Icons.search_off_rounded
                      : Icons.visibility_off_outlined,
                  title: _balanceFilter != _BalanceFilter.all
                      ? 'No matching balances'
                      : _searchQuery.isNotEmpty
                      ? 'No friends match "$_searchQuery"'
                      : 'All friends are hidden',
                  subtitle: _balanceFilter != _BalanceFilter.all
                      ? 'Tap the active filter chip to view all friends.'
                      : _searchQuery.isNotEmpty
                      ? 'Try searching by a different name or email.'
                      : 'Expand hidden friends below to manage them.',
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 28,
                  ),
                )
              else ...[
                if (activePartners.isNotEmpty) ...[
                  if (settledPartners.isNotEmpty)
                    _buildGroupLabel('ACTIVE BALANCES'),
                  ...activePartners.map(
                    (partner) => _buildPartnerTile(context, partner, splitVM),
                  ),
                ],
                if (settledPartners.isNotEmpty) ...[
                  if (activePartners.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _buildGroupLabel('SETTLED & OTHERS'),
                  ],
                  ...settledPartners.map(
                    (partner) => _buildPartnerTile(context, partner, splitVM),
                  ),
                ],
              ],

              // Collapsible Hidden Friends section
              if (hiddenPartners.isNotEmpty) ...[
                const SizedBox(height: 16),
                Center(
                  child: InkWell(
                    onTap: () {
                      AppHaptics.selectionClick(context);
                      setState(() => _showHiddenFriends = !_showHiddenFriends);
                    },
                    borderRadius: AppRadii.smBorder,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showHiddenFriends
                                ? Icons.keyboard_arrow_up_rounded
                                : Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _showHiddenFriends
                                ? 'Hide hidden friends (${hiddenPartners.length})'
                                : 'Show hidden friends (${hiddenPartners.length})',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (_showHiddenFriends) ...[
                  const SizedBox(height: 8),
                  ...hiddenPartners.map(
                    (partner) => _buildPartnerTile(
                      context,
                      partner,
                      splitVM,
                      isHidden: true,
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildGroupLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 6, top: 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, SplitViewModel splitVM) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final net = splitVM.netBalance;
    final totalOwed = splitVM.totalOwedToUser;
    final totalOwes = splitVM.totalUserOwes;
    final isOwed = net > 0;
    final isSettledUp = net.abs() < 0.005;
    final totalVolume = totalOwed + totalOwes;
    final accentColor = isSettledUp
        ? theme.colorScheme.primary
        : isOwed
        ? semantics.income
        : semantics.expense;

    return SummaryHeroCard(
      padding: const EdgeInsets.all(18),
      accentColor: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Overall Balance',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              HeroStatusPill(
                label: isSettledUp
                    ? 'Settled'
                    : (isOwed ? 'You are owed' : 'You owe'),
                icon: isSettledUp
                    ? Icons.check_circle_outline_rounded
                    : (isOwed
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded),
                color: accentColor,
              ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: net.abs()),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) {
              final formatted = CurrencyFormatter.format(value);
              final prefix = isSettledUp ? '' : (isOwed ? '+' : '-');
              return Text(
                '$prefix$formatted',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: isSettledUp
                      ? theme.colorScheme.onSurface
                      : accentColor,
                  letterSpacing: -0.8,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
            isSettledUp
                ? 'All shared expenses are settled up'
                : 'Tap either tile below to filter friends',
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (totalVolume > 0) ...[
            const SizedBox(height: 12),
            HeroRatioBar(
              leftValue: totalOwed,
              rightValue: totalOwes,
              height: 5,
            ),
            const SizedBox(height: 14),
          ] else ...[
            const SizedBox(height: 16),
          ],

          // Interactive breakdown filter tiles (shared geometry with Home card)
          Row(
            children: [
              Expanded(
                child: HeroMetricTile(
                  label: 'You are owed',
                  amount: totalOwed,
                  icon: Icons.arrow_downward_rounded,
                  accentColor: semantics.income,
                  isSelected: _balanceFilter == _BalanceFilter.owedToYou,
                  onTap: () => _toggleBalanceFilter(_BalanceFilter.owedToYou),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: HeroMetricTile(
                  label: 'You owe',
                  amount: totalOwes,
                  icon: Icons.arrow_upward_rounded,
                  accentColor: semantics.expense,
                  isSelected: _balanceFilter == _BalanceFilter.youOwe,
                  onTap: () => _toggleBalanceFilter(_BalanceFilter.youOwe),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPartnerTile(
    BuildContext context,
    ProfileModel partner,
    SplitViewModel splitVM, {
    bool isHidden = false,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final summary = splitVM.getPartnerBalance(partner.id);
    final net = summary.net;
    final splitCount = summary.splitCount;
    final isOwed = net > 0;
    final isSettledUp = net.abs() < 0.005;
    final avatarColors = AvatarColors.forKey(partner.id, isDark: isDark);

    return Opacity(
      opacity: isHidden ? 0.65 : 1.0,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 4),
        clipBehavior: Clip.antiAlias,
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.lgBorder,
          side: BorderSide(color: semantics.cardBorder),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: AppRadii.lgBorder),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 5,
          ),
          onTap: () {
            AppHaptics.selectionClick(context);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => UserSplitDetailPage(partner: partner),
              ),
            );
          },
          leading: CircleAvatar(
            radius: 22,
            backgroundColor: avatarColors.background,
            child: Text(
              partner.displayName.isNotEmpty
                  ? partner.displayName[0].toUpperCase()
                  : '?',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: avatarColors.foreground,
              ),
            ),
          ),
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  partner.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isHidden) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.visibility_off_outlined,
                  size: 15,
                  color: semantics.warning,
                ),
              ],
            ],
          ),
          subtitle: Text(
            splitCount == 0
                ? 'No shared expenses'
                : '$splitCount shared ${splitCount == 1 ? 'expense' : 'expenses'}',
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (isSettledUp)
                    Text(
                      'settled up',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: semantics.mutedText,
                      ),
                    )
                  else ...[
                    Text(
                      isOwed ? 'owes you' : 'you owe',
                      style: TextStyle(
                        fontSize: 11,
                        color: semantics.mutedText,
                      ),
                    ),
                    Text(
                      CurrencyFormatter.format(net.abs()),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isOwed ? semantics.income : semantics.expense,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddFriendDialog(BuildContext context, SplitViewModel splitVM) {
    AppHaptics.selectionClick(context);
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadii.heroBorder),
          icon: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.person_add_rounded,
              color: theme.colorScheme.primary,
              size: 28,
            ),
          ),
          title: Text(
            'Add Friend',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Add someone to split expenses with, even if they are not on the app.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Friend Name',
                    hintText: 'e.g. Rohan Verma',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    filled: true,
                    fillColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.05,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadii.mdBorder,
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Please enter a name';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (formKey.currentState?.validate() ?? false) {
                  AppHaptics.mediumImpact(context);
                  final name = nameController.text.trim();
                  await splitVM.addCustomProfile(name: name);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$name added to friends'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                }
              },
              child: const Text('Add Friend'),
            ),
          ],
        );
      },
    );
  }
}
