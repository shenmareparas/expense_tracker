import 'package:material_ui/material_ui.dart';

import '../../../theme/app_tokens.dart';

/// Shared M3 Expressive card shell used across Login, Forgot Password, and Update Password.
class AuthCardShell extends StatelessWidget {
  final Widget icon;
  final String title;
  final String subtitle;
  final Widget child;
  final PreferredSizeWidget? appBar;

  const AuthCardShell({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    this.appBar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: appBar,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [
                    Color.alphaBlend(
                      primary.withValues(alpha: 0.12),
                      Colors.black,
                    ),
                    Colors.black,
                  ]
                : [
                    Color.alphaBlend(
                      primary.withValues(alpha: 0.08),
                      Colors.white,
                    ),
                    Colors.white,
                  ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 30,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF0C0C10)
                        : theme.colorScheme.surface,
                    borderRadius: AppRadii.heroBorder,
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : primary.withValues(alpha: 0.08),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.35 : 0.06,
                        ),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 78,
                          height: 78,
                          decoration: ShapeDecoration(
                            color: primary.withValues(
                              alpha: isDark ? 0.16 : 0.10,
                            ),
                            shape: MaterialShapeBorder(
                              shape: MaterialShapes.cookie9Sided,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: icon,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmallEmphasized
                            ?.copyWith(letterSpacing: -0.4),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 28),
                      child,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
