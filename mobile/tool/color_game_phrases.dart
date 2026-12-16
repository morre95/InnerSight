import 'dart:io';

import 'package:innersight_mobile/src/color_game.dart';

/// Supplies everything the color game can say to the browser clip exporter.
void main() {
  final figures = [
    ...figuresOf(FigureColor.values, const []),
    ...figuresOf(FigureColor.values, FigureShape.values),
  ];
  stdout.writeln(rightPhrase);
  for (final figure in figures) {
    stdout.writeln(findPhrase(figure));
    stdout.writeln(wrongPhrase(figure));
  }
  // The number of a figure on the screen: a round has at most as many
  // figures as there are colors with shapes.
  final mostFiguresInRound =
      FigureColor.values.length * FigureShape.values.length;
  for (var number = 1; number <= mostFiguresInRound; number++) {
    stdout.writeln(number);
  }
}
