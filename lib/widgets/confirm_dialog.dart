import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/haptics.dart';
import 'app_dialog.dart';

/// Shared M3 Expressive confirmation dialog with tonal icon halo.
Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required IconData icon,
  Color? accentColor,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool isDestructive = false,
  bool solidConfirm = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final theme = Theme.of(dialogCtx);
      final semantics = AppSemanticColors.of(dialogCtx);
      final color =
          accentColor ??
          (isDestructive ? semantics.expense : theme.colorScheme.primary);

      return AppDialogShell(
        icon: icon,
        accentColor: color,
        title: title,
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          AppDialogButtons(
            cancelLabel: cancelLabel,
            onCancel: () {
              AppHaptics.selectionClick(dialogCtx);
              Navigator.pop(dialogCtx, false);
            },
            confirmLabel: confirmLabel,
            accentColor: color,
            solidConfirm: solidConfirm,
            onConfirm: () {
              if (isDestructive) {
                AppHaptics.vibrate(dialogCtx);
              } else {
                AppHaptics.mediumImpact(dialogCtx);
              }
              Navigator.pop(dialogCtx, true);
            },
          ),
        ],
      );
    },
  );
  return result == true;
}
