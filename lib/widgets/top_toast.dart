import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// Animated top overlay toast banner used for non-blocking export feedback.
class TopToastWidget extends StatefulWidget {
  final double topOffset;
  final String message;
  final IconData icon;
  final bool isError;
  final bool isDark;
  final VoidCallback onDismiss;

  const TopToastWidget({
    super.key,
    required this.topOffset,
    required this.message,
    required this.icon,
    required this.isError,
    required this.isDark,
    required this.onDismiss,
  });

  @override
  State<TopToastWidget> createState() => _TopToastWidgetState();
}

class _TopToastWidgetState extends State<TopToastWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(vsync: this, value: 0.0);
    _fadeAnimation = _controller.drive(
      Tween<double>(begin: 0.0, end: 1.0).chain(
        CurveTween(curve: const Interval(0.0, 0.7, curve: Curves.easeOut)),
      ),
    );
    _slideAnimation = _controller.drive(
      Tween<Offset>(begin: const Offset(0, -0.45), end: Offset.zero),
    );
    _controller.animateWith(
      SpringSimulation(Springs.expressiveDefaultSpatial, 0.0, 1.0, 0.0),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final semantics = AppSemanticColors.of(context);
    final accentColor = widget.isError ? semantics.expense : semantics.income;
    final borderColor = accentColor.withValues(alpha: 0.5);

    final bgColor = widget.isError
        ? (widget.isDark ? const Color(0xFF2A1515) : const Color(0xFFFEF2F2))
        : (widget.isDark ? const Color(0xFF1E2038) : const Color(0xFFF0FDF4));

    return Positioned(
      top: widget.topOffset,
      left: 16,
      right: 16,
      child: Material(
        type: MaterialType.transparency,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: GestureDetector(
              onTap: widget.onDismiss,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: AppRadii.mdBorder,
                  border: Border.all(color: borderColor, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(widget.icon, size: 18, color: accentColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        widget.message,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: widget.isDark
                              ? Colors.white
                              : const Color(0xFF111827),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
