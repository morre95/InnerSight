import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'color_game.dart';
import 'color_result_board.dart';
import 'figure_view.dart';
import 'swipe_surface.dart';
import 'tts_speaker.dart';

/// The color game: the voice asks for a figure, and the whole screen shows
/// one figure at a time for the player to go through.
///
/// A swipe from right to left brings in the next figure and one from left to
/// right the one before, a swipe up says again which figure to find, and a
/// double-tap locks in the figure on the screen. Nothing is drawn on top of
/// the figure, so the player meets nothing but its color and shape.
class ColorGameScreen extends StatefulWidget {
  const ColorGameScreen({
    super.key,
    required this.roundCount,
    required this.figures,
  });

  final int roundCount;

  /// The figures every round is played with.
  final List<Figure> figures;

  @override
  State<ColorGameScreen> createState() => _ColorGameScreenState();
}

class _ColorGameScreenState extends State<ColorGameScreen> {
  final TtsSpeaker _speaker = TtsSpeaker();
  late final ColorGameSession _session;
  bool _hasEndedEarly = false;

  void _say(String phrase) => unawaited(_speaker.say(phrase));

  @override
  void initState() {
    super.initState();
    _session = ColorGameSession(
      roundCount: widget.roundCount,
      figures: widget.figures,
      say: _say,
    );
  }

  @override
  void dispose() {
    unawaited(_speaker.dispose());
    super.dispose();
  }

  void _showNext() => setState(_session.showNext);

  void _showPrevious() => setState(_session.showPrevious);

  void _lockIn() => setState(_session.lockIn);

  void _onSwipe(SwipeDirection direction) {
    switch (direction) {
      case SwipeDirection.left:
        _showNext();
      case SwipeDirection.right:
        _showPrevious();
      case SwipeDirection.up:
        _session.repeatSought();
      case SwipeDirection.down:
        break;
    }
  }

  /// The arrow keys go the other way round from the swipes: a swipe pulls
  /// the next figure in from the right, and the right arrow key goes to it.
  void _onArrowKey(SwipeDirection direction) {
    switch (direction) {
      case SwipeDirection.right:
        _showNext();
      case SwipeDirection.left:
        _showPrevious();
      case SwipeDirection.up:
        _session.repeatSought();
      case SwipeDirection.down:
        break;
    }
  }

  void _endEarly() {
    if (_session.rounds.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    unawaited(_speaker.stop());
    setState(() {
      _hasEndedEarly = true;
    });
  }

  Future<void> _showGameControls() async {
    final endsSession = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('End the session'),
              onTap: () => Navigator.pop(context, true),
            ),
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Keep playing'),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (endsSession == true) _endEarly();
  }

  @override
  Widget build(BuildContext context) {
    if (_session.isFinished || _hasEndedEarly) {
      return Scaffold(
        body: ColorResultBoard(
          rounds: _session.rounds,
          onDone: () => Navigator.of(context).pop(),
        ),
      );
    }
    final figure = _session.shown;
    // The system back gesture is a swipe from the screen edge, which a
    // blindfolded player makes by accident. Use the explicit end action.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SwipeSurface(
          onSwipe: _onSwipe,
          onArrowKey: _onArrowKey,
          onDoubleTap: _lockIn,
          onLongPress: kIsWeb ? null : _showGameControls,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FigureView(figure: figure),
              // A browser has no long press to open the game controls with.
              if (kIsWeb)
                SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      onPressed: _endEarly,
                      icon: const Icon(Icons.close),
                      color: shapeColorOn(screenColorFor(figure.color)),
                      tooltip: 'End the session',
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
