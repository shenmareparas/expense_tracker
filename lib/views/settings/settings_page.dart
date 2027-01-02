import '../settings/activity_page.dart';

import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/app_tokens.dart';
import '../../utils/avatar_colors.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../viewmodels/notification_viewmodel.dart';
import '../../viewmodels/split_viewmodel.dart';
import '../../viewmodels/theme_viewmodel.dart';
import '../../viewmodels/transaction_viewmodel.dart';
import '../../viewmodels/update_viewmodel.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/app_dropdown.dart';
import '../../widgets/confirm_dialog.dart';
import '../home/widgets/export_pdf_bottom_sheet.dart';
import 'manage_categories_page.dart';
import 'widgets/update_dialog.dart';

/// Settings screen with account profile card, 1-tap theme switcher,
/// preferences, data export, and sign-out confirmation.
class SettingsPage extends StatelessWidget {
  final ScrollController? scrollController;
  const SettingsPage({super.key, this.scrollController});

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ListView(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
      children: [
        // Account Profile Header Card
        Consumer<AuthViewModel>(
          builder: (context, authVM, _) {
            final name = authVM.currentUserName;
            final email = authVM.currentUserEmail;
            final avatarColors = AvatarColors.forKey(
              email.isNotEmpty ? email : name,
              isDark: isDark,
            );
            return Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadii.xlBorder,
                side: BorderSide(color: semantics.cardBorder),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: avatarColors.background,
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                        style: TextStyle(
                          fontSize: 20,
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
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (email.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              email,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),

        // Appearance (1-tap Theme Switcher)
        _buildSectionHeader(context, 'APPEARANCE'),
        _buildSettingsCard(
          context: context,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.palette_outlined,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Theme Mode',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Consumer<ThemeViewModel>(
                    builder: (context, themeVM, _) {
                      return SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('System'),
                            icon: Icon(Icons.brightness_auto_rounded, size: 17),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Light'),
                            icon: Icon(Icons.light_mode_rounded, size: 17),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Dark'),
                            icon: Icon(Icons.dark_mode_rounded, size: 17),
                          ),
                        ],
                        selected: {themeVM.themeMode},
                        onSelectionChanged: (selection) {
                          AppHaptics.selectionClick(context);
                          themeVM.setThemeMode(selection.first);
                        },
                        style: SegmentedButton.styleFrom(
                          side: BorderSide(color: semantics.cardBorder),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            if (theme.platform != TargetPlatform.iOS) ...[
              Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: semantics.cardBorder,
              ),
              ListTile(
                leading: Icon(
                  Icons.color_lens_outlined,
                  color: theme.colorScheme.primary,
                ),
                title: const Text(
                  'Dynamic Colors',
                  style: TextStyle(fontWeight: FontWeight.w500),
                ),
                subtitle: const Text(
                  'Match accents with your system wallpaper',
                ),
                trailing: Consumer<ThemeViewModel>(
                  builder: (context, themeVM, _) {
                    return Switch(
                      value: themeVM.useDynamicColor,
                      onChanged: (value) {
                        themeVM.setUseDynamicColor(value);
                        if (value) AppHaptics.lightImpact(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 24),

        _buildSectionHeader(context, 'SECURITY & PRIVACY'),
        _buildSettingsCard(
          context: context,
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.visibility_off_outlined),
              title: const Text('Privacy mode'),
              subtitle: const Text('Hide amounts on this device'),
              value: PrivacyMode.enabled,
              onChanged: PrivacyMode.change,
            ),
            ListTile(
              leading: const Icon(Icons.history_rounded),
              title: const Text('Activity log'),
              subtitle: const Text('Account, transactions and splits'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ActivityPage()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        // Preferences
        _buildSectionHeader(context, 'PREFERENCES'),
        _buildSettingsCard(
          context: context,
          children: [
            ListTile(
              leading: Icon(
                Icons.category_outlined,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Manage Categories',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('Add, edit, or reorder categories'),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () {
                AppHaptics.selectionClick(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const ManageCategoriesPage(),
                  ),
                );
              },
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            ListTile(
              leading: Icon(
                Icons.vibration_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Haptic Feedback',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('Tactile response on taps and actions'),
              trailing: Consumer<ThemeViewModel>(
                builder: (context, settingsVM, _) {
                  return Switch(
                    value: settingsVM.hapticEnabled,
                    onChanged: (value) {
                      settingsVM.setHapticEnabled(value);
                      if (value) AppHaptics.lightImpact(context);
                    },
                  );
                },
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            ListTile(
              leading: Icon(
                Icons.swipe_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Swipe Gestures',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text(
                'Swipe to delete, duplicate, or settle items',
              ),
              trailing: Consumer<ThemeViewModel>(
                builder: (context, settingsVM, _) {
                  return Switch(
                    value: settingsVM.swipeGesturesEnabled,
                    onChanged: (value) {
                      AppHaptics.selectionClick(context);
                      settingsVM.setSwipeGesturesEnabled(value);
                    },
                  );
                },
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            Consumer<NotificationViewModel>(
              builder: (context, notificationVM, _) {
                final subtitle = !notificationVM.isFirebaseReady
                    ? 'Split & settlement alerts (Firebase setup required)'
                    : notificationVM.enabled &&
                          !notificationVM.permissionGranted
                    ? 'Permission denied in system settings'
                    : 'Split additions, settlements, and updates';
                return SwitchListTile(
                  secondary: Icon(
                    Icons.notifications_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text(
                    'Push Notifications',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(subtitle),
                  value: notificationVM.enabled,
                  onChanged: notificationVM.isBusy
                      ? null
                      : (value) {
                          AppHaptics.selectionClick(context);
                          notificationVM.setEnabled(value);
                        },
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Analytics Preferences
        _buildSectionHeader(context, 'ANALYTICS'),
        _buildSettingsCard(
          context: context,
          children: [
            ListTile(
              leading: Icon(
                Icons.tab_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Default Tab',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('Opened first in Analytics'),
              trailing: Consumer<ThemeViewModel>(
                builder: (context, themeVM, _) {
                  const tabNames = {
                    'net': 'Net Balance',
                    'expense': 'Expense',
                    'income': 'Income',
                  };
                  return AppDropdownButton<String>(
                    value: themeVM.defaultAnalyticsTab,
                    onChanged: (String? value) {
                      if (value != null) {
                        AppHaptics.selectionClick(context);
                        themeVM.setDefaultAnalyticsTab(value);
                      }
                    },
                    items: themeVM.analyticsTabOrder.map((key) {
                      return DropdownMenuItem<String>(
                        value: key,
                        child: Text(tabNames[key] ?? key),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            ListTile(
              leading: Icon(
                Icons.reorder_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Tab Order',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('Reorder Analytics hero card tabs'),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () {
                AppHaptics.selectionClick(context);
                _showReorderTabsDialog(context);
              },
            ),
          ],
        ),
        const SizedBox(height: 24),

        // Data & Export
        _buildSectionHeader(context, 'DATA & EXPORT'),
        _buildSettingsCard(
          context: context,
          children: [
            ListTile(
              leading: Icon(
                Icons.picture_as_pdf_outlined,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Export Statement (PDF)',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('View, share, or save filtered reports'),
              trailing: const Icon(Icons.chevron_right_rounded, size: 20),
              onTap: () {
                AppHaptics.selectionClick(context);
                showExportPdfBottomSheet(context);
              },
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            ListTile(
              leading: Icon(
                Icons.sync_rounded,
                color: theme.colorScheme.primary,
              ),
              title: const Text(
                'Refresh & Clear Cache',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: const Text('Force reload all records from server'),
              onTap: () async {
                AppHaptics.selectionClick(context);
                await Future.wait([
                  Provider.of<TransactionViewModel>(
                    context,
                    listen: false,
                  ).clearCacheAndRefresh(),
                  Provider.of<CategoryViewModel>(
                    context,
                    listen: false,
                  ).loadCategories(forceRefresh: true),
                  Provider.of<SplitViewModel>(
                    context,
                    listen: false,
                  ).loadSplitExpenses(forceRefresh: true),
                ]);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cache cleared & data refreshed'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
            ),
            Divider(
              height: 1,
              indent: 16,
              endIndent: 16,
              color: semantics.cardBorder,
            ),
            Consumer<UpdateViewModel>(
              builder: (context, updateVM, _) {
                final release = updateVM.latestRelease;
                final subtitle = updateVM.isChecking
                    ? 'Checking GitHub Releases...'
                    : updateVM.hasUpdate && release != null
                    ? 'Version ${release.version} is available'
                    : 'Check GitHub for the latest version';
                return ListTile(
                  leading: Icon(
                    updateVM.hasUpdate
                        ? Icons.system_update_rounded
                        : Icons.update_rounded,
                    color: updateVM.hasUpdate
                        ? semantics.income
                        : theme.colorScheme.primary,
                  ),
                  title: const Text(
                    'Check for Updates',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(subtitle),
                  trailing: updateVM.isChecking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : updateVM.hasUpdate
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: semantics.income.withValues(alpha: 0.14),
                            borderRadius: AppRadii.pillBorder,
                          ),
                          child: Text(
                            'NEW',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: semantics.income,
                            ),
                          ),
                        )
                      : const Icon(Icons.chevron_right_rounded, size: 20),
                  onTap: updateVM.isChecking
                      ? null
                      : () async {
                          AppHaptics.selectionClick(context);
                          final hasUpdate = await updateVM.checkForUpdates(
                            manual: true,
                          );
                          if (!context.mounted) return;
                          if (hasUpdate) {
                            await showUpdateDialog(context);
                          } else {
                            final msg =
                                updateVM.errorMessage ??
                                'You are on the latest version';
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(msg),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 28),

        // Sign Out
        FilledButton.icon(
          onPressed: () async {
            final confirm = await showAppConfirmDialog(
              context: context,
              title: 'Sign Out',
              message: 'Are you sure you want to sign out of your account?',
              icon: Icons.logout_rounded,
              accentColor: semantics.expense,
              confirmLabel: 'Sign Out',
              isDestructive: true,
            );
            if (confirm && context.mounted) {
              Provider.of<AuthViewModel>(context, listen: false).signOut();
            }
          },
          icon: const Icon(Icons.logout_rounded, size: 20),
          label: const Text(
            'Sign Out',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: semantics.expense.withValues(alpha: 0.12),
            foregroundColor: semantics.expense,
            padding: const EdgeInsets.symmetric(vertical: 16),
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: AppRadii.lgBorder),
          ),
        ),
        const SizedBox(height: 28),

        // Footer
        Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Made with ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Icon(
                  Icons.favorite_rounded,
                  color: theme.colorScheme.primary,
                  size: 14,
                ),
                Text(
                  ' by Paras Shenmare',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Consumer<UpdateViewModel>(
              builder: (context, updateVM, _) {
                final version = updateVM.currentVersion.isNotEmpty
                    ? updateVM.currentVersion
                    : '1.4.0';
                return Text(
                  'Expense Tracker v$version',
                  style: TextStyle(fontSize: 11, color: semantics.mutedText),
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 6, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  Widget _buildSettingsCard({
    required BuildContext context,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.lgBorder,
        side: BorderSide(color: semantics.cardBorder),
      ),
      color: theme.colorScheme.surface,
      child: Column(children: children),
    );
  }

  void _showReorderTabsDialog(BuildContext context) {
    final themeVM = Provider.of<ThemeViewModel>(context, listen: false);
    final localOrder = List<String>.from(themeVM.analyticsTabOrder);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            const tabNames = {
              'net': 'Net Balance',
              'expense': 'Expense',
              'income': 'Income',
            };
            const tabIcons = {
              'net': Icons.account_balance_wallet_outlined,
              'expense': Icons.arrow_upward_rounded,
              'income': Icons.arrow_downward_rounded,
            };
            final tabColors = {
              'net': theme.colorScheme.primary,
              'expense': semantics.expense,
              'income': semantics.income,
            };

            return AppDialogShell(
              icon: Icons.reorder_rounded,
              title: 'Customize Tab Order',
              content: SizedBox(
                height: 230,
                child: ReorderableListView(
                  onReorderItem: (int oldIndex, int newIndex) {
                    setState(() {
                      final item = localOrder.removeAt(oldIndex);
                      localOrder.insert(newIndex, item);
                    });
                    themeVM.setAnalyticsTabOrder(localOrder);
                  },
                  children: localOrder.map((key) {
                    final color = tabColors[key] ?? theme.colorScheme.primary;
                    final icon = tabIcons[key] ?? Icons.tab_rounded;
                    return Container(
                      key: ValueKey(key),
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : theme.colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.25),
                        borderRadius: AppRadii.mdBorder,
                        border: Border.all(color: semantics.cardBorder),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        leading: Icon(
                          Icons.drag_indicator_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        title: Text(
                          tabNames[key] ?? key,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: color, size: 17),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              actions: [
                AppDialogButtons(
                  confirmLabel: 'Done',
                  onConfirm: () {
                    AppHaptics.selectionClick(dialogCtx);
                    Navigator.pop(dialogCtx);
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}
