import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';

/// Material 3 Expressive pull-to-refresh wrapper backed by
/// [LoadingIndicator.contained].
///
/// Morphs deterministically from `circle` to `softBurst` as the user pulls
/// down, then hands over seamlessly to the indeterminate morphing indicator
/// while [onRefresh] executes.
class ExpressiveRefreshIndicator extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final Widget child;
  final double triggerDistance;

  const ExpressiveRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.triggerDistance = 84.0,
  });

  @override
  State<ExpressiveRefreshIndicator> createState() =>
      _ExpressiveRefreshIndicatorState();
}

class _ExpressiveRefreshIndicatorState extends State<ExpressiveRefreshIndicator>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _dragDistance = ValueNotifier<double>(0.0);
  late final AnimationController _settleController;
  bool _isRefreshing = false;
  bool _armed = false;
  double _pullStartValue = 0.0;

  @override
  void initState() {
    super.initState();
    _settleController = AnimationController.unbounded(vsync: this, value: 0.0)
      ..addListener(() {
        _dragDistance.value = _settleController.value.clamp(
          0.0,
          widget.triggerDistance * 1.4,
        );
      });
  }

  @override
  void dispose() {
    _settleController.dispose();
    _dragDistance.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _settleController.stop();
    _settleController.value = _dragDistance.value;
    _settleController.animateWith(
      SpringSimulation(
        Springs.expressiveFastSpatial,
        _dragDistance.value,
        target,
        0.0,
      ),
    );
  }

  Future<void> _startRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    _animateTo(widget.triggerDistance * 0.78);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
          _armed = false;
        });
        _animateTo(0.0);
      }
    }
  }

  bool _onScrollNotification(ScrollNotification notification) {
    if (_isRefreshing) return false;
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification) {
      _settleController.stop();
      _pullStartValue = _dragDistance.value;
    } else if (notification is OverscrollNotification) {
      if (notification.overscroll < 0) {
        final next = (_dragDistance.value - notification.overscroll * 0.55)
            .clamp(0.0, widget.triggerDistance * 1.35);
        _dragDistance.value = next;
        final isArmed = next >= widget.triggerDistance;
        if (isArmed && !_armed) {
          _armed = true;
          AppHaptics.selectionClick(context);
        } else if (!isArmed && _armed) {
          _armed = false;
        }
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels > 0 && _dragDistance.value > 0) {
        _dragDistance.value = 0.0;
        _armed = false;
      } else if (notification.scrollDelta != null &&
          notification.scrollDelta! > 0 &&
          _dragDistance.value > 0) {
        final next = (_dragDistance.value - notification.scrollDelta!).clamp(
          0.0,
          widget.triggerDistance * 1.35,
        );
        _dragDistance.value = next;
        if (next < widget.triggerDistance) _armed = false;
      }
    } else if (notification is ScrollEndNotification) {
      if (_armed) {
        _startRefresh();
      } else if (_dragDistance.value > 0 || _pullStartValue > 0) {
        _animateTo(0.0);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: _onScrollNotification,
      child: Stack(
        alignment: Alignment.topCenter,
        children: [
          widget.child,
          ValueListenableBuilder<double>(
            valueListenable: _dragDistance,
            builder: (context, distance, _) {
              if (!_isRefreshing && distance <= 2.0) {
                return const SizedBox.shrink();
              }
              final progress = (distance / widget.triggerDistance).clamp(
                0.0,
                1.0,
              );
              final topOffset = (distance - 44.0).clamp(-48.0, 28.0);
              return Positioned(
                top: topOffset,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: _isRefreshing ? 1.0 : progress.clamp(0.15, 1.0),
                    child: Transform.scale(
                      scale: _isRefreshing
                          ? 1.0
                          : (0.65 + (0.35 * progress)).clamp(0.65, 1.0),
                      child: LoadingIndicator.contained(
                        value: _isRefreshing ? null : progress,
                        semanticsLabel: 'Refreshing',
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
