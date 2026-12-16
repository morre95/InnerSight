import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'color_game.dart';
import 'color_game_screen.dart';
import 'tts_speaker.dart';

const int defaultRoundCount = 10;
const int maxRoundCount = 50;

/// The colors that are chosen when the screen is opened.
const Set<FigureColor> defaultColors = {
  FigureColor.blue,
  FigureColor.red,
  FigureColor.yellow,
  FigureColor.green,
};

/// Where a color game is set up: how many rounds to play, which colors the
/// screen can show, and which shapes, if any, are drawn in the middle of it.
class ColorGameSetupScreen extends StatefulWidget {
  const ColorGameSetupScreen({super.key});

  @override
  State<ColorGameSetupScreen> createState() => _ColorGameSetupScreenState();
}

class _ColorGameSetupScreenState extends State<ColorGameSetupScreen> {
  int _roundCount = defaultRoundCount;
  final Set<FigureColor> _colors = {...defaultColors};
  final Set<FigureShape> _shapes = {};

  void _setChosen<Choice>(Set<Choice> chosen, Choice choice, bool isChosen) {
    setState(() {
      if (isChosen) {
        chosen.add(choice);
      } else {
        chosen.remove(choice);
      }
    });
  }

  void _startGame(List<Figure> figures) {
    TtsSpeaker.enableBrowserAudio();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ColorGameScreen(roundCount: _roundCount, figures: figures),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // In the order the colors and shapes are offered in, whatever order they
    // were chosen in.
    final figures = figuresOf(
      FigureColor.values.where(_colors.contains),
      FigureShape.values.where(_shapes.contains),
    );
    // With one figure there is nothing to tell apart.
    final canStart = figures.length >= 2;
    return Scaffold(
      appBar: AppBar(title: const Text('Color game')),
      // The button stays in view below the choices, which scroll.
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(
                    kIsWeb
                        ? 'The voice asks for a color. Press the right or left '
                              'arrow key to change the color of the screen, '
                              'and Space when you believe it shows the color '
                              'asked for. Press the up arrow key to hear the '
                              'color again.'
                        : 'The voice asks for a color. Swipe left or right to '
                              'change the color of the screen, and double-tap '
                              'when you believe it shows the color asked for. '
                              'Swipe up to hear the color again. Touch and '
                              'hold to end the session.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    roundCountLabel(_roundCount),
                    textAlign: TextAlign.center,
                    style: textTheme.titleLarge,
                  ),
                  Slider(
                    value: _roundCount.toDouble(),
                    min: 1,
                    max: maxRoundCount.toDouble(),
                    divisions: maxRoundCount - 1,
                    label: '$_roundCount',
                    onChanged: (value) => setState(() {
                      _roundCount = value.round();
                    }),
                  ),
                  const SizedBox(height: 12),
                  Text('Colors', style: textTheme.titleSmall),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final color in FigureColor.values)
                        FilterChip(
                          label: Text(color.name),
                          selected: _colors.contains(color),
                          onSelected: (isChosen) =>
                              _setChosen(_colors, color, isChosen),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Shapes', style: textTheme.titleSmall),
                  Text(
                    'A shape is drawn in the middle of the screen, and the '
                    'voice asks for it with the color. Choose none to play '
                    'with colors only.',
                    style: textTheme.bodySmall,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final shape in FigureShape.values)
                        FilterChip(
                          label: Text(shape.name),
                          selected: _shapes.contains(shape),
                          onSelected: (isChosen) =>
                              _setChosen(_shapes, shape, isChosen),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    canStart
                        ? 'Each round has ${figures.length} screens to go '
                              'through.'
                        : 'Choose at least two colors, or one color and two '
                              'shapes.',
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: canStart ? () => _startGame(figures) : null,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start game'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
