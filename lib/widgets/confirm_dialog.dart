import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/haptics.dart';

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

      return AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadii.heroBorder),
        icon: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 28),
        ),
        title: Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    AppHaptics.selectionClick(dialogCtx);
                    Navigator.pop(dialogCtx, false);
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadii.mdBorder,
                    ),
                    side: BorderSide(
                      color: theme.colorScheme.outline.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    cancelLabel,
                    style: TextStyle(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    if (isDestructive) {
                      AppHaptics.vibrate(dialogCtx);
                    } else {
                      AppHaptics.mediumImpact(dialogCtx);
                    }
                    Navigator.pop(dialogCtx, true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: solidConfirm
                        ? color
                        : color.withValues(alpha: 0.14),
                    foregroundColor: solidConfirm ? Colors.white : color,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadii.mdBorder,
                    ),
                  ),
                  child: Text(
                    confirmLabel,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  return result == true;
}
