import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/profile.dart';
import '../../models/split_expense.dart';
import '../../theme/app_tokens.dart';
import '../../utils/avatar_colors.dart';
import '../../utils/category_icons.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/date_formatter.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/theme_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state_view.dart';
import '../../widgets/expressive_refresh_indicator.dart';
import '../../widgets/rounded_dismissible.dart';
import 'add_split_page.dart';

enum _SplitStatusFilter { all, pending, settled }

/// Detail page displaying shared split expenses with a specific partner.
class UserSplitDetailPage extends StatefulWidget {
  final ProfileModel partner;

  const UserSplitDetailPage({super.key, required this.partner});

  @override
  State<UserSplitDetailPage> createState() => _UserSplitDetailPageState();
}

class _UserSplitDetailPageState extends State<UserSplitDetailPage> {
  _SplitStatusFilter _statusFilter = _SplitStatusFilter.all;

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Consumer<SplitViewModel>(
      builder: (context, splitVM, child) {
        final currentUserId = splitVM.currentUserId;
        final currentPartner =
            splitVM.profiles.cast<ProfileModel?>().firstWhere(
              (p) => p?.id == widget.partner.id,
              orElse: () => null,
            ) ??
            widget.partner;

        final allPartnerSplits = splitVM.splitExpenses.where((s) {
          return (s.payerId == currentPartner.id &&
                  s.borrowerId == currentUserId) ||
              (s.borrowerId == currentPartner.id && s.payerId == currentUserId);
        }).toList();

        double sumOwedToUser = 0.0;
        double sumUserOwes = 0.0;
        int pendingCount = 0;
        int settledCount = 0;

        for (final s in allPartnerSplits) {
          if (s.status == 'pending') {
            pendingCount++;
            if (s.payerId == currentUserId) {
              sumOwedToUser += s.amount;
            } else if (s.borrowerId == currentUserId) {
              sumUserOwes += s.amount;
            }
          } else {
            settledCount++;
          }
        }

        final visibleSplits = allPartnerSplits.where((s) {
          return switch (_statusFilter) {
            _SplitStatusFilter.all => true,
            _SplitStatusFilter.pending => s.status == 'pending',
            _SplitStatusFilter.settled => s.status == 'settled',
          };
        }).toList();

        final netBalance = sumOwedToUser - sumUserOwes;
        final isOwed = netBalance > 0;
        final canSettle = allPartnerSplits.every(
          (s) => s.status != 'pending' || s.canSettle(currentUserId),
        );
        final isSettledUp = netBalance.abs() < 0.005;
        final avatarColors = AvatarColors.forKey(
          currentPartner.id,
          isDark: isDark,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(
              currentPartner.displayName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            actions: [
              if (splitVM.isCustomFriend(currentPartner.id))
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: 'Rename friend',
                  onPressed: () =>
                      _showEditFriendDialog(context, splitVM, currentPartner),
                ),
              IconButton(
                icon: Icon(
                  splitVM.isFriendHidden(currentPartner.id)
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: splitVM.isFriendHidden(currentPartner.id)
                      ? semantics.warning
                      : null,
                ),
                tooltip: splitVM.isFriendHidden(currentPartner.id)
                    ? 'Unhide friend'
                    : 'Hide friend',
                onPressed: () async {
                  AppHaptics.lightImpact(context);
                  await splitVM.toggleHideFriend(currentPartner.id);
                  if (context.mounted) {
                    final isHidden = splitVM.isFriendHidden(currentPartner.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isHidden
                              ? '${currentPartner.displayName} hidden from split list'
                              : '${currentPartner.displayName} is now visible',
                        ),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
              if (splitVM.isCustomFriend(currentPartner.id))
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: semantics.expense,
                  ),
                  tooltip: 'Delete friend',
                  onPressed: () async {
                    final confirm = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete ${currentPartner.displayName}',
                      message:
                          'Are you sure you want to remove ${currentPartner.displayName} from your friends list?',
                      icon: Icons.person_remove_rounded,
                      confirmLabel: 'Delete',
                      isDestructive: true,
                      solidConfirm: true,
                    );
                    if (confirm) {
                      await splitVM.deleteCustomProfile(currentPartner.id);
                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${currentPartner.displayName} removed from friends',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    }
                  },
                ),
            ],
          ),
          body: ExpressiveRefreshIndicator(
            onRefresh: () => Future.wait([
              splitVM.loadSplitExpenses(forceRefresh: true),
              splitVM.loadProfiles(forceRefresh: true),
            ]),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                // Partner Header Summary Card
                Card(
                  elevation: 0,
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.xlBorder,
                    side: BorderSide(color: semantics.cardBorder),
                  ),
                  color: theme.colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 28,
                              backgroundColor: avatarColors.background,
                              child: Text(
                                currentPartner.displayName.isNotEmpty
                                    ? currentPartner.displayName[0]
                                          .toUpperCase()
                                    : '?',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: avatarColors.foreground,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    currentPartner.displayName,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (currentPartner.email.isNotEmpty)
                                    Text(
                                      currentPartner.email,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  const SizedBox(height: 6),
                                  if (isSettledUp)
                                    Text(
                                      'Settled up with ${currentPartner.displayName}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: semantics.mutedText,
                                      ),
                                    )
                                  else
                                    Text(
                                      isOwed
                                          ? 'owes you ${CurrencyFormatter.format(netBalance.abs())}'
                                          : 'you owe ${CurrencyFormatter.format(netBalance.abs())}',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: isOwed
                                            ? semantics.income
                                            : semantics.expense,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Action Buttons Row
                        Row(
                          children: [
                            Expanded(
                              child: splitVM.canUndoSettleUp(currentPartner.id)
                                  ? OutlinedButton.icon(
                                      onPressed: () async {
                                        final txVM =
                                            Provider.of<TransactionViewModel>(
                                              context,
                                              listen: false,
                                            );
                                        final confirm = await showAppConfirmDialog(
                                          context: context,
                                          title: 'Undo Settle Up?',
                                          message:
                                              'Revert the last settlement with ${currentPartner.displayName} back to pending and remove the settlement transaction?',
                                          icon: Icons.undo_rounded,
                                          accentColor: semantics.warning,
                                          confirmLabel: 'Undo Settle',
                                          solidConfirm: true,
                                        );
                                        if (confirm && context.mounted) {
                                          await splitVM.undoLastSettleUp(
                                            currentPartner.id,
                                            transactionVM: txVM,
                                          );
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Settlement undone for ${currentPartner.displayName}',
                                                ),
                                                duration: const Duration(
                                                  seconds: 2,
                                                ),
                                              ),
                                            );
                                          }
                                        }
                                      },
                                      icon: Icon(
                                        Icons.undo_rounded,
                                        size: 18,
                                        color: semantics.warning,
                                      ),
                                      label: Text(
                                        'Undo Settle',
                                        style: TextStyle(
                                          color: semantics.warning,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        side: BorderSide(
                                          color: semantics.warning,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: AppRadii.mdBorder,
                                        ),
                                      ),
                                    )
                                  : OutlinedButton.icon(
                                      onPressed: canSettle && !isSettledUp
                                          ? () async {
                                              final txVM =
                                                  Provider.of<
                                                    TransactionViewModel
                                                  >(context, listen: false);
                                              final confirm =
                                                  await showAppConfirmDialog(
                                                    context: context,
                                                    title:
                                                        'Settle Up with ${currentPartner.displayName}',
                                                    message:
                                                        'Record a settlement of ${CurrencyFormatter.format(netBalance.abs())} with ${currentPartner.displayName}? All pending splits will be marked settled.',
                                                    icon:
                                                        Icons.payments_rounded,
                                                    confirmLabel: 'Settle Up',
                                                    solidConfirm: true,
                                                  );
                                              if (confirm && context.mounted) {
                                                await splitVM
                                                    .settleUpWithPartner(
                                                      currentPartner.id,
                                                      partnerName:
                                                          currentPartner
                                                              .displayName,
                                                      transactionVM: txVM,
                                                    );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Settled up with ${currentPartner.displayName}',
                                                      ),
                                                      action: SnackBarAction(
                                                        label: 'UNDO',
                                                        onPressed: () {
                                                          splitVM
                                                              .undoLastSettleUp(
                                                                currentPartner
                                                                    .id,
                                                                transactionVM:
                                                                    txVM,
                                                              );
                                                        },
                                                      ),
                                                      duration: const Duration(
                                                        seconds: 6,
                                                      ),
                                                    ),
                                                  );
                                                }
                                              }
                                            }
                                          : null,
                                      icon: const Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Settle Up'),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: AppRadii.mdBorder,
                                        ),
                                      ),
                                    ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  AppHaptics.lightImpact(context);
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => AddSplitPage(
                                        initialPartner: currentPartner,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Add Split'),
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: AppRadii.mdBorder,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Status Filter Chips
                Row(
                  children: [
                    _statusChip(
                      'All (${allPartnerSplits.length})',
                      _SplitStatusFilter.all,
                    ),
                    const SizedBox(width: 8),
                    _statusChip(
                      'Pending ($pendingCount)',
                      _SplitStatusFilter.pending,
                    ),
                    const SizedBox(width: 8),
                    _statusChip(
                      'Settled ($settledCount)',
                      _SplitStatusFilter.settled,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                if (allPartnerSplits.isEmpty)
                  EmptyStateView(
                    icon: Icons.receipt_long_outlined,
                    title: 'No shared expenses yet',
                    subtitle:
                        'Split a bill with ${currentPartner.displayName} to start tracking who owes what.',
                    actionLabel: 'Add Split Expense',
                    actionIcon: Icons.add_rounded,
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            AddSplitPage(initialPartner: currentPartner),
                      ),
                    ),
                  )
                else if (visibleSplits.isEmpty)
                  EmptyStateView(
                    icon: Icons.check_circle_outline_rounded,
                    title: _statusFilter == _SplitStatusFilter.pending
                        ? 'Nothing pending!'
                        : 'No settled splits yet',
                    subtitle: _statusFilter == _SplitStatusFilter.pending
                        ? 'All expenses with ${currentPartner.displayName} are settled.'
                        : 'Settled expenses will appear here.',
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 32,
                    ),
                  )
                else
                  ...visibleSplits.map(
                    (split) => _buildSplitTile(
                      context,
                      split,
                      splitVM,
                      currentPartner,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statusChip(String label, _SplitStatusFilter filter) {
    final isSelected = _statusFilter == filter;
    final theme = Theme.of(context);
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        ),
      ),
      selected: isSelected,
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: AppRadii.pillBorder),
      side: BorderSide(
        color: isSelected
            ? theme.colorScheme.primary.withValues(alpha: 0.45)
            : theme.colorScheme.outline.withValues(alpha: 0.14),
      ),
      onSelected: (_) {
        AppHaptics.selectionClick(context);
        setState(() => _statusFilter = filter);
      },
    );
  }

  Widget _buildSplitTile(
    BuildContext context,
    SplitExpenseModel split,
    SplitViewModel splitVM,
    ProfileModel currentPartner,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isPayer = split.payerId == splitVM.currentUserId;
    final partnerName = isPayer ? split.displayBorrower : split.displayPayer;
    final isSettled = split.status == 'settled';
    final visual = CategoryIcons.forCategory(split.category);

    final swipeGesturesEnabled = context.select<ThemeViewModel, bool>(
      (vm) => vm.swipeGesturesEnabled,
    );

    return RoundedDismissible(
      key: Key('rd_${split.id}'),
      itemKey: Key(split.id),
      enabled:
          swipeGesturesEnabled &&
          (isPayer || split.canManage(splitVM.currentUserId)),
      allowDelete: split.canManage(splitVM.currentUserId),
      backgroundColor: semantics.expense,
      startToEndBackgroundColor: isSettled
          ? semantics.warning
          : semantics.income,
      startToEndIcon: isSettled
          ? Icons.undo_rounded
          : Icons.check_circle_outline_rounded,
      onSwipeRight: !isPayer
          ? null
          : () async {
              final confirm = await showAppConfirmDialog(
                context: context,
                title: isSettled ? 'Mark as Pending?' : 'Mark as Settled?',
                message: isSettled
                    ? 'Revert "${split.description}" back to pending?'
                    : 'Mark "${split.description}" as settled?',
                icon: isSettled
                    ? Icons.undo_rounded
                    : Icons.check_circle_outline_rounded,
                accentColor: isSettled ? semantics.warning : semantics.income,
                confirmLabel: isSettled ? 'Mark Pending' : 'Mark Settled',
              );
              if (!confirm || !context.mounted) return;
              final txVM = context.read<TransactionViewModel>();
              await splitVM.toggleSettled(split, transactionVM: txVM);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isSettled
                          ? 'Marked "${split.description}" as pending'
                          : 'Marked "${split.description}" as settled',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
      confirmDismiss: (_) => showAppConfirmDialog(
        context: context,
        title: 'Delete Split Expense',
        message: 'Are you sure you want to delete this split expense? This action cannot be undone.',
        icon: Icons.delete_forever_rounded,
        confirmLabel: 'Delete',
        isDestructive: true,
      ),
      onDismissed: (_) async {
        final transactionVM = context.read<TransactionViewModel>();
        await splitVM.deleteSplitExpense(
          split.id,
          transactionVM: transactionVM,
        );
      },
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        color: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadii.lgBorder,
          side: BorderSide(color: semantics.cardBorder),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: AppRadii.lgBorder),
          contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          onTap: () async {
            AppHaptics.lightImpact(context);
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => AddSplitPage(
                  initialPartner: currentPartner,
                  splitExpense: split,
                ),
              ),
            );
          },
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isSettled
                  ? theme.colorScheme.outline.withValues(alpha: 0.14)
                  : visual.color.withValues(alpha: isDark ? 0.2 : 0.12),
              borderRadius: AppRadii.mdBorder,
            ),
            alignment: Alignment.center,
            child: Icon(
              isSettled ? Icons.check_circle_outline_rounded : visual.icon,
              color: isSettled ? semantics.mutedText : visual.color,
              size: 20,
            ),
          ),
          title: Text(
            split.description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              decoration: isSettled ? TextDecoration.lineThrough : null,
              color: isSettled ? semantics.mutedText : null,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isPayer
                    ? 'You paid ${CurrencyFormatter.format(split.totalAmount, trimZeroDecimals: true)}'
                    : '$partnerName paid ${CurrencyFormatter.format(split.totalAmount, trimZeroDecimals: true)}',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                DateFormatter.formatDate(split.expenseDate.toLocal()),
                style: TextStyle(fontSize: 11, color: semantics.mutedText),
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    isSettled
                        ? 'settled'
                        : (isPayer ? 'you lent' : 'you borrowed'),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isSettled
                          ? semantics.mutedText
                          : (isPayer ? semantics.income : semantics.expense),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    CurrencyFormatter.format(split.amount),
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: isSettled
                          ? semantics.mutedText
                          : (isPayer ? semantics.income : semantics.expense),
                      decoration: isSettled ? TextDecoration.lineThrough : null,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              if (!isPayer && !split.canManage(splitVM.currentUserId))
                const Tooltip(
                  message: 'View only',
                  child: Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.lock_outline, size: 18),
                  ),
                )
              else if (isPayer)
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 19,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppRadii.mdBorder,
                  ),
                  onSelected: (value) async {
                    AppHaptics.selectionClick(context);
                    final txVM = Provider.of<TransactionViewModel>(
                      context,
                      listen: false,
                    );
                    if (value == 'toggle_status') {
                      await splitVM.toggleSettled(split, transactionVM: txVM);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isSettled
                                  ? 'Marked "${split.description}" as pending'
                                  : 'Marked "${split.description}" as settled',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem<String>(
                      value: 'toggle_status',
                      child: Row(
                        children: [
                          Icon(
                            isSettled
                                ? Icons.undo_rounded
                                : Icons.check_circle_outline_rounded,
                            size: 18,
                            color: isSettled
                                ? semantics.warning
                                : semantics.income,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            isSettled ? 'Mark as Pending' : 'Mark as Settled',
                            style: TextStyle(
                              color: isSettled
                                  ? semantics.warning
                                  : semantics.income,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditFriendDialog(
    BuildContext context,
    SplitViewModel splitVM,
    ProfileModel partner,
  ) async {
    AppHaptics.selectionClick(context);
    final newName = await showAppTextInputDialog(
      context: context,
      icon: Icons.edit_rounded,
      title: 'Edit Friend Name',
      labelText: 'Friend Name',
      hintText: 'e.g. Rohan Verma',
      prefixIcon: Icons.person_outline_rounded,
      confirmLabel: 'Save',
      initialValue: partner.displayName,
      emptyErrorText: 'Please enter a name',
    );
    if (newName == null) return;
    await splitVM.updateCustomProfile(id: partner.id, name: newName);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Friend renamed to $newName'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}
