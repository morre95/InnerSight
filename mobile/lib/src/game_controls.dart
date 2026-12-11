import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'guessing.dart';

/// A drag shorter than this many logical pixels is not a swipe.
const double minSwipeDistance = 48;

/// The answer a swipe gives: up both right, left color right, right rank
/// right, down miss. Returns null when the drag is too short to be a swipe.
GuessOutcome? swipeOutcome(Offset swipe) {
  if (swipe.distance < minSwipeDistance) {
    return null;
  }
  if (swipe.dx.abs() > swipe.dy.abs()) {
    return swipe.dx < 0 ? GuessOutcome.colorRight : GuessOutcome.rankRight;
  }
  return swipe.dy < 0 ? GuessOutcome.bothRight : GuessOutcome.miss;
}

/// The playing surface shared by the guided first card and a regular game.
class GameControls extends StatefulWidget {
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
  State<GameControls> createState() => _GameControlsState();
}

class _GameControlsState extends State<GameControls> {
  Offset _swipe = Offset.zero;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final outcome = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => GuessOutcome.bothRight,
      LogicalKeyboardKey.arrowLeft => GuessOutcome.colorRight,
      LogicalKeyboardKey.arrowRight => GuessOutcome.rankRight,
      LogicalKeyboardKey.arrowDown => GuessOutcome.miss,
      _ => null,
    };
    final isAdvance = event.logicalKey == LogicalKeyboardKey.space;
    final isRepeat =
        widget.onRepeatKey != null &&
        event.logicalKey == LogicalKeyboardKey.keyR;
    if (outcome == null && !isAdvance && !isRepeat) {
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent) {
      if (outcome != null) {
        widget.onAnswer(outcome);
      } else if (isRepeat) {
        widget.onRepeatKey!();
      } else {
        widget.onAdvance();
      }
    }
    // Consume game keys, including repeats, so the browser doesn't scroll.
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      focusNode: widget.focusNode,
      onKeyEvent: _onKeyEvent,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => _swipe = Offset.zero,
        onPanUpdate: (details) => _swipe += details.delta,
        onPanEnd: (_) {
          final outcome = swipeOutcome(_swipe);
          if (outcome != null) widget.onAnswer(outcome);
        },
        onDoubleTap: widget.onAdvance,
        onLongPress: widget.onLongPress,
        child: widget.child,
      ),
    );
  }
}
