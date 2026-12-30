import 'package:expense_tracker/utils/privacy_mode.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'math_operations_bar.dart';

/// Shared uppercase section label used across Add/Edit Transaction and Split forms.
class FormSectionLabel extends StatelessWidget {
  final String title;

  const FormSectionLabel(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.labelSmallEmphasized?.copyWith(
          letterSpacing: 0.9,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Shared hero `₹` amount input card with scoped focus/expression rebuilds so
/// typing in the amount field never rebuilds the surrounding form screen.
class HeroAmountInputCard extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final Color accentColor;
  final VoidCallback onEvaluate;

  const HeroAmountInputCard({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.accentColor,
    required this.onEvaluate,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => focusNode.requestFocus(),
          child: ListenableBuilder(
            listenable: focusNode,
            builder: (context, child) => AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.08 : 0.05),
                borderRadius: AppRadii.xlBorder,
                border: Border.all(
                  color: focusNode.hasFocus
                      ? accentColor.withValues(alpha: 0.45)
                      : accentColor.withValues(alpha: 0.16),
                  width: focusNode.hasFocus ? 1.6 : 1,
                ),
              ),
              child: child,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: accentColor.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(width: 6),
                IntrinsicWidth(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 90,
                      maxWidth: 260,
                    ),
                    child: TextField(
                      obscureText: PrivacyMode.enabled,
                      enableInteractiveSelection: !PrivacyMode.enabled,
                      controller: controller,
                      focusNode: focusNode,
                      autofocus: false,
                      textInputAction: TextInputAction.done,
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => onEvaluate(),
                      onTapOutside: (_) {
                        onEvaluate();
                        FocusScope.of(context).unfocus();
                      },
                      style: TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        letterSpacing: -0.8,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      decoration: InputDecoration(
                        hintText: '0',
                        hintStyle: TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.w700,
                          color: accentColor.withValues(alpha: 0.28),
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[0-9+\-*/÷×−().\s]'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([controller, focusNode]),
          builder: (context, _) => AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: focusNode.hasFocus
                ? MathOperationsBar(
                    controller: controller,
                    focusNode: focusNode,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

/// Shared sticky bottom action bar for Add/Edit Transaction and Split screens.
class StickySubmitBar extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isSaving;
  final IconData icon;
  final String label;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const StickySubmitBar({
    super.key,
    required this.onPressed,
    required this.isSaving,
    required this.icon,
    required this.label,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: semantics.cardBorder)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton.icon(
            onPressed: isSaving ? null : onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: backgroundColor,
              foregroundColor: foregroundColor,
              elevation: 0,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.lgBorder,
              ),
            ),
            icon: isSaving
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: foregroundColor ?? theme.colorScheme.onPrimary,
                    ),
                  )
                : Icon(icon, size: 22),
            label: Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );
  }
}
