import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../utils/haptics.dart';

/// Rounded swipe wrapper around [Dismissible] that keeps the action backdrop
/// smoothly filled behind the sliding card's rounded corners and animates the
/// action icon with drag progress and threshold haptic feedback.
///
/// When allowDelete is true, supports swipe-left ([DismissDirection.endToStart]) for deletion.
/// When [onSwipeRight] is provided, swipe-right ([DismissDirection.startToEnd])
/// is enabled and automatically snaps the card back into place after running.
class RoundedDismissible extends StatefulWidget {
  final Key itemKey;
  final Widget child;
  final Color backgroundColor;
  final IconData backgroundIcon;
  final Color? startToEndBackgroundColor;
  final IconData? startToEndIcon;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry margin;
  final ConfirmDismissCallback? confirmDismiss;
  final DismissDirectionCallback? onDismissed;
  final Future<void> Function()? onSwipeRight;
  final bool enabled;
  final bool allowDelete;

  const RoundedDismissible({
    super.key,
    required this.itemKey,
    required this.child,
    required this.backgroundColor,
    this.backgroundIcon = Icons.delete_rounded,
    this.startToEndBackgroundColor,
    this.startToEndIcon,
    this.borderRadius,
    this.margin = const EdgeInsets.symmetric(vertical: 4),
    this.confirmDismiss,
    this.onDismissed,
    this.onSwipeRight,
    this.enabled = true,
    this.allowDelete = true,
  });

  @override
  State<RoundedDismissible> createState() => _RoundedDismissibleState();
}

typedef _SwipeVisualState = ({
  DismissDirection? direction,
  double progress,
  bool thresholdReached,
});

class _RoundedDismissibleState extends State<RoundedDismissible> {
  final ValueNotifier<_SwipeVisualState> _dragState = ValueNotifier((
    direction: null,
    progress: 0.0,
    thresholdReached: false,
  ));

  @override
  void dispose() {
    _dragState.dispose();
    super.dispose();
  }

  Widget _buildAnimatedIcon({
    required IconData icon,
    required Alignment alignment,
    required EdgeInsets padding,
    required double slideDirection,
    required _SwipeVisualState drag,
  }) {
    final eased = Curves.easeOutCubic.transform(
      (drag.progress / 0.4).clamp(0.0, 1.0),
    );
    final opacity = eased;
    final baseScale = 0.65 + (0.40 * eased);
    final thresholdScale = drag.thresholdReached ? 1.18 : 1.0;
    final slideOffset = (1.0 - eased) * 10.0 * slideDirection;

    return Padding(
      padding: padding,
      child: Align(
        alignment: alignment,
        child: Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(slideOffset, 0),
            child: AnimatedScale(
              scale: baseScale * thresholdScale,
              duration: const Duration(milliseconds: 120),
              curve: Curves.easeOutBack,
              child: Icon(icon, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled ||
        (!widget.allowDelete && widget.onSwipeRight == null)) {
      return Padding(padding: widget.margin, child: widget.child);
    }

    final radius = widget.borderRadius ?? AppRadii.lgBorder;
    final hasRightAction = widget.onSwipeRight != null;

    return Padding(
      padding: widget.margin,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                // 1px inset prevents faint color bleed behind a semi-transparent
                // card border at rest while remaining seamless during swipe.
                padding: const EdgeInsets.all(1),
                child: ValueListenableBuilder<_SwipeVisualState>(
                  valueListenable: _dragState,
                  builder: (context, drag, _) {
                    final bool isSwipingRight =
                        drag.direction == DismissDirection.startToEnd;
                    final bool isSwipingLeft =
                        drag.direction == DismissDirection.endToStart;

                    final Color backdropColor;
                    final Widget? backdropIcon;
                    if (isSwipingRight && hasRightAction) {
                      backdropColor =
                          widget.startToEndBackgroundColor ??
                          widget.backgroundColor;
                      backdropIcon = _buildAnimatedIcon(
                        icon: widget.startToEndIcon ?? Icons.check_rounded,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: 20),
                        slideDirection: -1.0,
                        drag: drag,
                      );
                    } else if (isSwipingLeft || !hasRightAction) {
                      backdropColor = widget.backgroundColor;
                      backdropIcon = _buildAnimatedIcon(
                        icon: widget.backgroundIcon,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        slideDirection: 1.0,
                        drag: drag,
                      );
                    } else {
                      backdropColor = Colors.transparent;
                      backdropIcon = null;
                    }

                    return DecoratedBox(
                      decoration: BoxDecoration(
                        color: backdropColor,
                        borderRadius: radius,
                      ),
                      child: backdropIcon,
                    );
                  },
                ),
              ),
            ),
            Dismissible(
              key: widget.itemKey,
              direction: !widget.allowDelete
                  ? DismissDirection.startToEnd
                  : hasRightAction
                  ? DismissDirection.horizontal
                  : DismissDirection.endToStart,
              background: const SizedBox.shrink(),
              secondaryBackground: hasRightAction
                  ? const SizedBox.shrink()
                  : null,
              onUpdate: (details) {
                final prev = _dragState.value;
                final nextDir = details.progress > 0 ? details.direction : null;
                final nextProgress = details.progress.clamp(0.0, 1.0);
                final nextReached = details.reached;

                if (nextReached && !prev.thresholdReached) {
                  AppHaptics.selectionClick(context);
                }

                if (nextDir != prev.direction ||
                    (nextProgress - prev.progress).abs() > 0.01 ||
                    nextReached != prev.thresholdReached) {
                  _dragState.value = (
                    direction: nextDir,
                    progress: nextProgress,
                    thresholdReached: nextReached,
                  );
                }
              },
              confirmDismiss: (direction) async {
                if (direction == DismissDirection.startToEnd) {
                  await widget.onSwipeRight?.call();
                  return false;
                }
                return await widget.confirmDismiss?.call(direction) ?? true;
              },
              onDismissed: widget.onDismissed,
              child: widget.child,
            ),
          ],
        ),
      ),
    );
  }
}
