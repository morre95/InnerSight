import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'buzzer.dart';
import 'card_camera_view.dart';
import 'card_overlay.dart';
import 'card_picture.dart';
import 'cards.dart';
import 'dim_game_display.dart';
import 'example_uploader.dart';
import 'frame_prep.dart';
import 'game_controls.dart';
import 'game_display_preference.dart';
import 'guessing.dart';
import 'overlay_panel.dart';
import 'recognition.dart';
import 'result_board.dart';
import 'round_collector.dart';
import 'tts_speaker.dart';

enum _GameAction { switchCamera, endSession }

/// The guessing game accepts swipes and arrow keys for answers, and a
/// double-tap or Space to have the card read aloud and then to lock in.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.cardCount,
    required this.detector,
    required this.config,
    required this.minConfidence,
    required this.speaksResult,
    this.hideCameraPreview = true,
    required this.dimDisplay,
    this.uploader,
  });

  final int cardCount;
  final CardDetector detector;
  final ModelConfig config;

  /// Detections below this confidence are ignored.
  final double minConfidence;

  /// Whether the voice says the count of every answer when the game ends.
  final bool speaksResult;
  final bool hideCameraPreview;
  final GameDisplayPreference dimDisplay;

  /// Where the frames of misread cards are sent from the result board. Null
  /// when the misread cards are not collected.
  final ExampleUploader? uploader;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final GlobalKey<CardCameraViewState> _cameraView = GlobalKey();
  final TtsSpeaker _speaker = TtsSpeaker();
  final _activeLens = ValueNotifier<CameraLensDirection?>(null);

  late final GuessingSession _session;
  bool _hasEndedEarly = false;

  /// The card of the round being played, cut from the frame it was last read
  /// in.
  CardPicture? _picture;

  /// The card of every locked round, so the player can check afterwards what
  /// the model read.
  final List<CardPicture> _pictures = [];

  /// The whole frame the card of the round being played was last read in.
  /// Kept only when the misread cards are collected, as it is far larger
  /// than the picture of the card.
  RoundFrame? _frame;

  /// Holds the frame of every locked round, when the misread cards are
  /// collected.
  RoundCollector? _collector;

  void _say(String phrase) => unawaited(_speaker.say(phrase));

  @override
  void initState() {
    super.initState();
    _session = GuessingSession(
      cardCount: widget.cardCount,
      say: _say,
      buzz: (side) => unawaited(buzzFor(side)),
      spokenRanks: widget.config.spokenRanks,
      speaksResult: widget.speaksResult,
    );
    final uploader = widget.uploader;
    if (uploader != null) {
      _collector = RoundCollector(uploader: uploader, config: widget.config);
    }
  }

  void _onCards(
    PreparedFrame frame,
    List<RecognizedCard> cards,
    int latencyMs,
  ) {
    setState(() {
      final roundCard = _session.observe(cards);
      if (roundCard != null) {
        _picture = cropCardPicture(
          frame.rgbBytes,
          frame.uprightWidth,
          roundCard.detection.box,
        );
        if (_collector != null) {
          _frame = RoundFrame(
            rgbBytes: frame.rgbBytes,
            width: frame.uprightWidth,
            height: frame.uprightHeight,
            card: roundCard,
          );
        }
      }
    });
  }

  void _giveAnswer(GuessOutcome outcome) {
    setState(() {
      _session.giveAnswer(outcome);
    });
  }

  void _advance() {
    setState(() {
      final lockedRound = _session.advance();
      if (lockedRound != null) {
        // A round is only locked after its card was read, so it has a picture.
        _pictures.add(_picture!);
        _collector?.addRound(_frame!);
      }
    });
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
    final action = await showModalBottomSheet<_GameAction>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (DimGameDisplay.isSupported)
              GameDisplaySwitch.dimming(preference: widget.dimDisplay),
            ValueListenableBuilder(
              valueListenable: _activeLens,
              builder: (_, lens, _) => ListTile(
                leading: const Icon(Icons.cameraswitch),
                title: const Text('Switch camera'),
                enabled:
                    lens != null &&
                    (_cameraView.currentState?.hasSeveralCameras ?? false),
                onTap: () => Navigator.pop(context, _GameAction.switchCamera),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('End the session'),
              onTap: () => Navigator.pop(context, _GameAction.endSession),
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
    switch (action) {
      case _GameAction.switchCamera:
        await _cameraView.currentState?.switchCamera();
      case _GameAction.endSession:
        _endEarly();
      case null:
        break;
    }
  }

  @override
  void dispose() {
    _activeLens.dispose();
    unawaited(_speaker.dispose());
    _collector?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session.isFinished || _hasEndedEarly) {
      return Scaffold(
        body: ResultBoard(
          rounds: session.rounds,
          pictures: _pictures,
          collector: _collector,
          onDone: () => Navigator.of(context).pop(),
        ),
      );
    }
    // The system back gesture is a swipe from the screen edge, which a
    // blindfolded player makes by accident. Use the explicit end action.
    final game = PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GameControls(
          onAnswer: _giveAnswer,
          onAdvance: _advance,
          onLongPress: kIsWeb ? null : _showGameControls,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CardCameraView(
                key: _cameraView,
                detector: widget.detector,
                config: widget.config,
                minConfidence: widget.minConfidence,
                concealCard: widget.hideCameraPreview,
                preferredLensDirection: CameraLensDirection.front,
                onActiveLensChanged: kIsWeb
                    ? null
                    : (lens) => _activeLens.value = lens,
                onCards: _onCards,
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildRoundBanner(session),
                      _buildControlHints(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (DimGameDisplay.isSupported) {
      return ListenableBuilder(
        listenable: widget.dimDisplay,
        child: game,
        builder: (_, child) =>
            DimGameDisplay(enabled: widget.dimDisplay.enabled, child: child!),
      );
    }
    return game;
  }

  Widget _buildRoundBanner(GuessingSession session) {
    final card = session.card;
    final roundNumber = session.rounds.length + 1;
    // Until the card is read aloud, the banner does not tell which it is.
    final revealedCard = session.isRevealed ? card : null;
    final cardText = card == null
        ? 'Hold up a card'
        : revealedCard == null
        ? 'Card ready'
        : '${revealedCard.label} '
              '(${(revealedCard.detection.confidence * 100).round()}% sure)';
    return OverlayPanel(
      borderColor: revealedCard != null
          ? outlineColorFor(revealedCard.color)
          : Colors.white24,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Card $roundNumber of ${widget.cardCount}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                Text(
                  cardText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Answer: ${session.answer?.phrase ?? '-'}',
                  style: const TextStyle(color: Colors.white, fontSize: 15),
                ),
              ],
            ),
          ),
          if (!kIsWeb)
            _buildCameraIndicator()
          else ...[
            IconButton(
              onPressed: () =>
                  unawaited(_cameraView.currentState?.switchCamera()),
              icon: const Icon(Icons.cameraswitch),
              color: Colors.white70,
              tooltip: 'Switch camera',
            ),
            IconButton(
              onPressed: _endEarly,
              icon: const Icon(Icons.close),
              color: Colors.white70,
              tooltip: 'End the session',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCameraIndicator() {
    return ValueListenableBuilder(
      valueListenable: _activeLens,
      builder: (_, lens, _) {
        final (icon, label) = switch (lens) {
          CameraLensDirection.front => (Icons.camera_front, 'Front camera'),
          CameraLensDirection.back => (Icons.camera_rear, 'Back camera'),
          CameraLensDirection.external => (Icons.videocam, 'External camera'),
          null => (Icons.videocam_off_outlined, 'Camera inactive'),
        };
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white70),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ],
        );
      },
    );
  }

  Widget _buildControlHints() {
    return const OverlayPanel(
      child: Text(
        kIsWeb
            ? 'Use the arrow keys to rate your guess\n'
                  '↑ Both right   ← Color right   → Rank right   ↓ Miss\n'
                  'Press Space to hear the card and again to lock in'
            : 'Swipe up: both right   left: color right\n'
                  'Swipe right: rank right   down: miss\n'
                  'Double-tap: hear the card, then lock in\n'
                  'Hold for game controls',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white70, fontSize: 13),
      ),
    );
  }
}
