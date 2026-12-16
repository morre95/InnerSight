import 'dart:math';

import 'guessing.dart' show sessionFinishedPhrase;

/// The colors a screen of the color game can be filled with. The name of a
/// color is also what the voice calls it.
enum FigureColor { blue, red, yellow, green, orange, pink, gray, white, black }

/// The shapes that can be shown in the middle of a screen. The name of a
/// shape is also what the voice calls it.
enum FigureShape { circle, square, triangle, star, cross, heart, waves }

/// What one screen of the color game shows: a color that fills it, with or
/// without a shape in the middle.
class Figure {
  const Figure(this.color, [this.shape]);

  final FigureColor color;
  final FigureShape? shape;

  /// What the voice calls the figure: "blue", or "blue star" with a shape.
  String get name {
    final shape = this.shape;
    return shape == null ? color.name : '${color.name} ${shape.name}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Figure && color == other.color && shape == other.shape;

  @override
  int get hashCode => Object.hash(color, shape);

  @override
  String toString() => 'Figure($name)';
}

/// The figures a game is played with: every one of [colors] alone when no
/// shape is chosen, and otherwise every color with every one of [shapes].
///
/// Two figures can then share a color, so the shape must be told as well.
List<Figure> figuresOf(
  Iterable<FigureColor> colors,
  Iterable<FigureShape> shapes,
) {
  return [
    for (final color in colors)
      if (shapes.isEmpty)
        Figure(color)
      else
        for (final shape in shapes) Figure(color, shape),
  ];
}

/// One round of a session: the figure the voice asked for, and the one the
/// player locked in.
class FigureRound {
  const FigureRound({required this.sought, required this.chosen});

  final Figure sought;
  final Figure chosen;

  bool get isRight => chosen == sought;
}

/// How a number of rounds is written out: "1 round", "2 rounds".
String roundCountLabel(int count) => count == 1 ? '1 round' : '$count rounds';

/// Said when the figure that was locked in is the one asked for.
const String rightPhrase = 'Right';

/// What the voice says when [chosen] was locked in and is not the figure
/// asked for. It names the figure, so the player learns what they took for
/// the one asked for.
String wrongPhrase(Figure chosen) => 'Wrong. That was ${chosen.name}';

/// What the voice says to ask for [figure].
String findPhrase(Figure figure) => 'Find ${figure.name}';

/// What the voice says when a session ends: how many rounds were right and
/// how many wrong.
String spokenResult(List<FigureRound> rounds) {
  final rightCount = rounds.where((round) => round.isRight).length;
  return '$sessionFinishedPhrase. '
      'Right $rightCount. Wrong ${rounds.length - rightCount}.';
}

/// Runs the rounds of one color game and speaks every step, so it can be
/// played blindfolded.
///
/// In every round the voice asks for one of the [figures]. The player goes
/// through them on the screen and locks in the one they believe was asked
/// for.
///
/// [random] decides which figure is asked for and the order the figures are
/// shown in.
class ColorGameSession {
  ColorGameSession({
    required this.roundCount,
    required List<Figure> figures,
    required this.say,
    Random? random,
  }) : _figures = List.of(figures),
       _random = random ?? Random() {
    _startRound();
    say(findPhrase(_sought));
  }

  final int roundCount;
  final void Function(String phrase) say;
  final List<Figure> _figures;
  final Random _random;

  final List<FigureRound> _rounds = [];
  late Figure _sought;
  int _shownIndex = 0;

  /// The rounds that are locked in, in the order they were played.
  List<FigureRound> get rounds => List.unmodifiable(_rounds);

  bool get isFinished => _rounds.length == roundCount;

  /// The figure the voice asked for in the round being played.
  Figure get sought => _sought;

  /// The figure on the screen.
  Figure get shown => _figures[_shownIndex];

  /// Puts the next figure on the screen; after the last one comes the first.
  void showNext() => _show(_shownIndex + 1);

  /// Puts the figure shown before on the screen; before the first one comes
  /// the last.
  void showPrevious() => _show(_shownIndex - 1);

  /// Says once more which figure to find.
  void repeatSought() => say(findPhrase(_sought));

  /// Puts another figure on the screen and says its number.
  ///
  /// The number tells the player that the screen changed and how far round
  /// they have come. The figure is never named, as that would give it away.
  void _show(int index) {
    _shownIndex = index % _figures.length;
    say('${_shownIndex + 1}');
  }

  /// Ends the round with the figure on the screen as the answer, and says
  /// how it went. Then the voice asks for the figure of the next round, or
  /// says the result after the last one.
  void lockIn() {
    final round = FigureRound(sought: _sought, chosen: shown);
    _rounds.add(round);
    final verdict = round.isRight ? rightPhrase : wrongPhrase(round.chosen);
    if (isFinished) {
      say('$verdict. ${spokenResult(_rounds)}');
      return;
    }
    _startRound();
    say('$verdict. ${findPhrase(_sought)}');
  }

  /// Puts the figures in a new order, so the place of a figure in one round
  /// tells nothing about the next, and chooses the one to ask for.
  void _startRound() {
    _figures.shuffle(_random);
    _sought = _figures[_random.nextInt(_figures.length)];
    _shownIndex = 0;
  }
}
