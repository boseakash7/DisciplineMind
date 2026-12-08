import 'package:flutter/material.dart';

/// Fades and lifts a list item into place, each one a little after the one
/// above it. Used for the analyst directory so the list settles in rather
/// than appearing all at once.
class AnalystEntrance extends StatelessWidget {
  const AnalystEntrance({
    super.key,
    required this.index,
    required this.child,
    this.duration = const Duration(milliseconds: 420),
    this.stagger = const Duration(milliseconds: 90),
  });

  final int index;
  final Widget child;
  final Duration duration;
  final Duration stagger;

  @override
  Widget build(BuildContext context) {
    final delay = stagger * index;

    return TweenAnimationBuilder<double>(
      // Keyed per position so a reordered or reloaded list replays.
      key: ValueKey('analyst-entrance-$index'),
      tween: Tween(begin: 0, end: 1),
      duration: duration + delay,
      curve: Interval(
        delay.inMilliseconds / (duration + delay).inMilliseconds,
        1,
        curve: Curves.easeOutCubic,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
