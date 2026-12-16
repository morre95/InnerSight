import 'package:flutter/widgets.dart';

import 'guessing.dart';
import 'swipe_surface.dart';

/// The answer a swipe gives: up both right, left color right, right rank
/// right, down miss.
GuessOutcome swipeOutcome(SwipeDirection direction) {
  return switch (direction) {
    SwipeDirection.up => GuessOutcome.bothRight,
    SwipeDirection.left => GuessOutcome.colorRight,
    SwipeDirection.right => GuessOutcome.rankRight,
    SwipeDirection.down => GuessOutcome.miss,
  };
}

/// The playing surface shared by the guided first card and a regular game:
/// a swipe or an arrow key gives an answer, a double-tap or Space takes the
/// round one step on.
class GameControls extends StatelessWidget {
  const GameControls({
    super.key,
    required this.onAnswer,
    required this.onAdvance,
    this.onLongPress,
    this.onRepeatKey,
    this.focusNode,
    required this.child,
  });

  final ValueChanged<GuessOutcome> onAnswer;
  final VoidCallback onAdvance;
  final VoidCallback? onLongPress;
  final VoidCallback? onRepeatKey;
  final FocusNode? focusNode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SwipeSurface(
      focusNode: focusNode,
      onSwipe: (direction) => onAnswer(swipeOutcome(direction)),
      onDoubleTap: onAdvance,
      onLongPress: onLongPress,
      onRepeatKey: onRepeatKey,
      child: child,
    );
  }
}
