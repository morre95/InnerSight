import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A drag shorter than this many logical pixels is not a swipe.
const double minSwipeDistance = 48;

/// The way a swipe goes.
enum SwipeDirection { up, down, left, right }

/// The direction of a swipe; a slanted swipe goes by its main direction.
/// Returns null when the drag is too short to be a swipe.
SwipeDirection? swipeDirection(Offset swipe) {
  if (swipe.distance < minSwipeDistance) {
    return null;
  }
  if (swipe.dx.abs() > swipe.dy.abs()) {
    return swipe.dx < 0 ? SwipeDirection.left : SwipeDirection.right;
  }
  return swipe.dy < 0 ? SwipeDirection.up : SwipeDirection.down;
}

/// A playing surface for a player who cannot see it: the whole of it takes
/// swipes, a double-tap and a long press, wherever the finger lands.
///
/// With a keyboard, Space stands in for the double-tap and the arrow keys for
/// the swipes.
class SwipeSurface extends StatefulWidget {
  const SwipeSurface({
    super.key,
    required this.onSwipe,
    required this.onDoubleTap,
    this.onArrowKey,
    this.onLongPress,
    this.onRepeatKey,
    this.focusNode,
    required this.child,
  });

  final ValueChanged<SwipeDirection> onSwipe;

  /// Called with the direction of an arrow key. Without it, an arrow key
  /// counts as a swipe in its direction.
  final ValueChanged<SwipeDirection>? onArrowKey;

  /// Called for a double-tap and for Space.
  final VoidCallback onDoubleTap;
  final VoidCallback? onLongPress;

  /// Called for the R key.
  final VoidCallback? onRepeatKey;
  final FocusNode? focusNode;
  final Widget child;

  @override
  State<SwipeSurface> createState() => _SwipeSurfaceState();
}

class _SwipeSurfaceState extends State<SwipeSurface> {
  Offset _swipe = Offset.zero;

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => SwipeDirection.up,
      LogicalKeyboardKey.arrowLeft => SwipeDirection.left,
      LogicalKeyboardKey.arrowRight => SwipeDirection.right,
      LogicalKeyboardKey.arrowDown => SwipeDirection.down,
      _ => null,
    };
    final isDoubleTap = event.logicalKey == LogicalKeyboardKey.space;
    final isRepeat =
        widget.onRepeatKey != null &&
        event.logicalKey == LogicalKeyboardKey.keyR;
    if (direction == null && !isDoubleTap && !isRepeat) {
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent) {
      if (direction != null) {
        (widget.onArrowKey ?? widget.onSwipe)(direction);
      } else if (isRepeat) {
        widget.onRepeatKey!();
      } else {
        widget.onDoubleTap();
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
          final direction = swipeDirection(_swipe);
          if (direction != null) widget.onSwipe(direction);
        },
        onDoubleTap: widget.onDoubleTap,
        onLongPress: widget.onLongPress,
        child: widget.child,
      ),
    );
  }
}
