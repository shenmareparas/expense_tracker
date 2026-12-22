import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/haptics.dart';

/// Shared M3 Expressive dialog shell enforcing consistent width, corner radius,
/// tonal icon halo, centered header, content padding, and full-width actions.
class AppDialogShell extends StatelessWidget {
  final IconData icon;
  final Color? accentColor;
  final String title;
  final Widget content;
  final List<Widget> actions;

  const AppDialogShell({
    super.key,
    required this.icon,
    required this.title,
    required this.content,
    required this.actions,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accentColor ?? theme.colorScheme.primary;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: AppRadii.heroBorder),
      icon: Container(
        width: 58,
        height: 58,
        decoration: ShapeDecoration(
          color: color.withValues(alpha: 0.13),
          shape: MaterialShapeBorder(shape: MaterialShapes.cookie9Sided),
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: color, size: 28),
      ),
      title: Text(
        title,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLargeEmphasized,
      ),
      contentPadding: AppDialogTokens.contentPadding,
      content: SizedBox(width: double.maxFinite, child: content),
      actionsAlignment: MainAxisAlignment.center,
      actionsPadding: AppDialogTokens.actionsPadding,
      actions: actions,
    );
  }
}

/// Shared cancel/confirm button row matching `showAppConfirmDialog` styling.
class AppDialogButtons extends StatelessWidget {
  final String? cancelLabel;
  final VoidCallback? onCancel;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final Color? accentColor;
  final bool solidConfirm;

  const AppDialogButtons({
    super.key,
    this.cancelLabel,
    this.onCancel,
    required this.confirmLabel,
    required this.onConfirm,
    this.accentColor,
    this.solidConfirm = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accentColor ?? theme.colorScheme.primary;

    final confirmButton = FilledButton(
      onPressed: onConfirm,
      style: FilledButton.styleFrom(
        backgroundColor: solidConfirm ? color : color.withValues(alpha: 0.14),
        foregroundColor: solidConfirm ? Colors.white : color,
        padding: const EdgeInsets.symmetric(vertical: 12),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
      ),
      child: Text(
        confirmLabel,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );

    if (cancelLabel == null || onCancel == null) {
      return SizedBox(width: double.infinity, child: confirmButton);
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onCancel,
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: AppRadii.mdBorder),
              side: BorderSide(
                color: theme.colorScheme.outline.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              cancelLabel!,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: confirmButton),
      ],
    );
  }
}

/// Shared tonal input field decoration for form dialogs.
InputDecoration appDialogInputDecoration(
  BuildContext context, {
  required String labelText,
  required String hintText,
  IconData? prefixIcon,
}) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 20) : null,
    counterText: '',
    filled: true,
    fillColor: isDark
        ? Colors.white.withValues(alpha: 0.05)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
    border: OutlineInputBorder(
      borderRadius: AppRadii.mdBorder,
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: AppRadii.mdBorder,
      borderSide: BorderSide(
        color: theme.colorScheme.primary.withValues(alpha: 0.6),
        width: 1.5,
      ),
    ),
  );
}

/// Shows a consistent single-field input dialog, owning and disposing its
/// [TextEditingController] automatically. Returns the trimmed string or `null`
/// if cancelled.
Future<String?> showAppTextInputDialog({
  required BuildContext context,
  required IconData icon,
  required String title,
  String? subtitle,
  required String labelText,
  required String hintText,
  IconData? prefixIcon,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  String initialValue = '',
  String emptyErrorText = 'Please enter a value',
  int? maxLength,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AppTextInputDialog(
      icon: icon,
      title: title,
      subtitle: subtitle,
      labelText: labelText,
      hintText: hintText,
      prefixIcon: prefixIcon,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialValue: initialValue,
      emptyErrorText: emptyErrorText,
      maxLength: maxLength,
    ),
  );
}

class _AppTextInputDialog extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String labelText;
  final String hintText;
  final IconData? prefixIcon;
  final String confirmLabel;
  final String cancelLabel;
  final String initialValue;
  final String emptyErrorText;
  final int? maxLength;

  const _AppTextInputDialog({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.labelText,
    required this.hintText,
    this.prefixIcon,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.initialValue,
    required this.emptyErrorText,
    this.maxLength,
  });

  @override
  State<_AppTextInputDialog> createState() => _AppTextInputDialogState();
}

class _AppTextInputDialogState extends State<_AppTextInputDialog> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    AppHaptics.mediumImpact(context);
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppDialogShell(
      icon: widget.icon,
      title: widget.title,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.subtitle != null) ...[
              Text(
                widget.subtitle!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _controller,
              autofocus: true,
              maxLength: widget.maxLength,
              maxLengthEnforcement: widget.maxLength != null
                  ? MaxLengthEnforcement.enforced
                  : MaxLengthEnforcement.none,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              decoration: appDialogInputDecoration(
                context,
                labelText: widget.labelText,
                hintText: widget.hintText,
                prefixIcon: widget.prefixIcon,
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return widget.emptyErrorText;
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        AppDialogButtons(
          cancelLabel: widget.cancelLabel,
          onCancel: () {
            AppHaptics.selectionClick(context);
            Navigator.pop(context);
          },
          confirmLabel: widget.confirmLabel,
          onConfirm: _submit,
        ),
      ],
    );
  }
}
