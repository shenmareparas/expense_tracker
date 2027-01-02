import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme/app_tokens.dart';
import '../../../viewmodels/update_viewmodel.dart';
import '../../../widgets/app_dialog.dart';

/// Displays an in-app update dialog for a newer GitHub release with release
/// notes, download progress, checksum error handling, and skip/later actions.
Future<void> showUpdateDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const _UpdateDialog(),
  );
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Consumer<UpdateViewModel>(
      builder: (context, updateVM, _) {
        final release = updateVM.latestRelease;
        if (release == null) {
          return const SizedBox.shrink();
        }

        final isDownloading = updateVM.isDownloading;
        final percent = (updateVM.downloadProgress * 100).round();
        final sizeLabel = release.formattedApkSize;

        return PopScope(
          canPop: !isDownloading,
          child: AppDialogShell(
            icon: Icons.system_update_rounded,
            title: 'Update Available',
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: AppRadii.pillBorder,
                      ),
                      child: Text(
                        'v${updateVM.currentVersion} → v${release.version}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    if (sizeLabel != null && updateVM.isAndroid)
                      Text(
                        sizeLabel,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (release.body.isNotEmpty) ...[
                  Text(
                    "WHAT'S NEW",
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 180),
                    child: SingleChildScrollView(
                      child: Text(
                        release.body,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
                ],
                if (isDownloading) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Downloading update...',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '$percent%',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: updateVM.downloadProgress),
                ],
                if (updateVM.errorMessage != null && !isDownloading) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: semantics.expense.withValues(alpha: 0.1),
                      borderRadius: AppRadii.mdBorder,
                    ),
                    child: Text(
                      updateVM.errorMessage!,
                      style: TextStyle(fontSize: 12, color: semantics.expense),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              if (!isDownloading) ...[
                TextButton(
                  onPressed: () async {
                    await updateVM.skipVersion(release.version);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Skip'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Later'),
                ),
                FilledButton(
                  onPressed: () => updateVM.downloadAndInstall(),
                  child: Text(
                    updateVM.isAndroid ? 'Update Now' : 'View on GitHub',
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
