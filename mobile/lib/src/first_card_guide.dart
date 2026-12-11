import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'announcer.dart';
import 'buzzer.dart';
import 'card_camera_view.dart';
import 'cards.dart';
import 'first_card_prompt.dart';
import 'game_controls.dart';
import 'guessing.dart';
import 'recognition.dart';
import 'tts_speaker.dart';

extension on FirstCardPrompt {
  String get text => textFor(web: kIsWeb);
}

enum _Step {
  setup('Get ready'),
  warmup('Try a known card'),
  shuffle('Shuffle your cards'),
  practice('Your practice card'),
  finished('Practice complete');

  const _Step(this.title);
  final String title;
}

class FirstCardGuide extends StatefulWidget {
  const FirstCardGuide({
    super.key,
    required this.model,
    required this.retryModel,
    required this.minConfidence,
  });

  final AsyncSnapshot<CardModel> model;
  final VoidCallback retryModel;
  final double minConfidence;

  @override
  State<FirstCardGuide> createState() => _FirstCardGuideState();
}

class _FirstCardGuideState extends State<FirstCardGuide> {
  final _speaker = TtsSpeaker();
  final _camera = GlobalKey<CardCameraViewState>();
  final _controlsFocus = FocusNode();
  var _warmupWatcher = CardWatcher();
  bool _heardKnownCard = false;
  GuessingSession? _round;
  _Step _step = _Step.setup;
  String _instruction = FirstCardPrompt.setup.text;

  @override
  void initState() {
    super.initState();
    _repeat();
  }

  void _repeat() => unawaited(_speaker.say(_instruction));

  void _instruct(String text, {_Step? step}) {
    setState(() {
      if (step != null) _step = step;
      _instruction = text;
    });
    _repeat();
  }

  void _openCamera() {
    _warmupWatcher = CardWatcher();
    _heardKnownCard = false;
    _round = null;
    _instruct(FirstCardPrompt.warmup.text, step: _Step.warmup);
  }

  void _observe(List<RecognizedCard> cards) {
    if (_step == _Step.practice) {
      _round!.observe(cards);
      return;
    }
    if (_step != _Step.warmup) return;
    final sighting = _warmupWatcher.observe(cards);
    if (_heardKnownCard) {
      // Wait until the known card really left the camera before a blind draw.
      if (_warmupWatcher.settled == null) {
        _instruct(FirstCardPrompt.shuffle.text, step: _Step.shuffle);
      }
      return;
    }

    final card = sighting.settledCard;
    final warning = holdingWarning(sighting);
    if (card == null && warning == null) return;
    String? cue;
    if (card != null) {
      if (card.color == CardColor.back) {
        cue = backSidePhrase;
      } else {
        _heardKnownCard = true;
        cue = spokenName(
          card.face,
          spokenRanks: widget.model.requireData.config.spokenRanks,
        );
      }
    }
    if (warning != null) cue = withWarning(cue, warning);
    final prompt = _heardKnownCard
        ? FirstCardPrompt.remove
        : FirstCardPrompt.warmup;
    _instruct('$cue. ${prompt.text}');
  }

  void _advance() {
    switch (_step) {
      case _Step.shuffle:
        // The readiness button disappears here. Keep keyboard play on the surface.
        _controlsFocus.requestFocus();
        _round = GuessingSession(
          cardCount: 1,
          spokenRanks: widget.model.requireData.config.spokenRanks,
          buzz: (side) => unawaited(buzzFor(side)),
          say: _roundCue,
        );
      case _Step.practice:
        _round!.advance();
      default:
        _repeat();
    }
  }

  /// Combine a game cue and its next instruction into a single utterance.
  /// Calling the speaker twice would interrupt the card name or chosen answer.
  void _roundCue(String cue) {
    if (cue == readyPhrase) {
      _instruct(FirstCardPrompt.draw.text, step: _Step.practice);
      return;
    }
    final round = _round!;
    if (round.isFinished) {
      _instruct(FirstCardPrompt.finished.text, step: _Step.finished);
      return;
    }
    final prompt = round.card == null
        ? FirstCardPrompt.draw
        : !round.isRevealed
        ? FirstCardPrompt.guess
        : round.answer == null
        ? FirstCardPrompt.answer
        : FirstCardPrompt.confirm;
    _instruct('$cue. ${prompt.text}');
  }

  @override
  void dispose() {
    _controlsFocus.dispose();
    unawaited(_speaker.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeCamera = _step != _Step.setup && _step != _Step.finished;
    final instructions = _instructions();
    final Widget body;
    if (activeCamera) {
      final model = widget.model.requireData;
      body = GameControls(
        focusNode: _controlsFocus,
        onAdvance: _advance,
        onAnswer: (outcome) => _round?.giveAnswer(outcome),
        onLongPress: _repeat,
        onRepeatKey: _repeat,
        child: LayoutBuilder(
          builder: (_, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ColoredBox(
                  color: Colors.black,
                  child: CardCameraView(
                    key: _camera,
                    config: model.config,
                    detector: model.detector,
                    minConfidence: widget.minConfidence,
                    preferredLensDirection: CameraLensDirection.front,
                    concealCard: _step != _Step.warmup,
                    errorPadding: const EdgeInsets.all(8),
                    onCards: (_, cards, _) => _observe(cards),
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: constraints.maxHeight / 2,
                ),
                child: instructions,
              ),
            ],
          ),
        ),
      );
    } else {
      body = Center(child: instructions);
    }
    return PopScope(
      canPop: !activeCamera,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_step.title),
          leading: IconButton(
            tooltip: 'Exit guide',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            if (_step == _Step.warmup)
              IconButton(
                tooltip: 'Switch camera',
                icon: const Icon(Icons.cameraswitch),
                onPressed: () => _camera.currentState?.switchCamera(),
              ),
            IconButton(
              tooltip: 'Repeat instruction',
              icon: const Icon(Icons.replay),
              onPressed: _repeat,
            ),
          ],
        ),
        body: SafeArea(child: body),
      ),
    );
  }

  Widget _instructions() {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_instruction, style: textTheme.titleMedium),
              if (_step == _Step.setup) ...[
                const SizedBox(height: 20),
                if (widget.model.hasError) ...[
                  const Text('The card model could not be loaded.'),
                  FilledButton(
                    onPressed: widget.retryModel,
                    child: const Text('Try again'),
                  ),
                ] else if (!widget.model.hasData)
                  const Text('Loading the card model...')
                else
                  FilledButton.icon(
                    onPressed: _openCamera,
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Open camera'),
                  ),
              ],
              if (_step == _Step.shuffle)
                FilledButton(
                  onPressed: _advance,
                  child: const Text('I’m ready'),
                ),
              if (_step == _Step.finished) ...[
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Start game'),
                ),
                TextButton(
                  onPressed: _openCamera,
                  child: const Text('Practice again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
