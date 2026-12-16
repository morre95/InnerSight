import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:innersight_mobile/src/color_game.dart';

const _blue = Figure(FigureColor.blue);
const _red = Figure(FigureColor.red);
const _green = Figure(FigureColor.green);
const _yellow = Figure(FigureColor.yellow);

/// Goes through the figures until [figure] is on the screen.
void _show(ColorGameSession session, Figure figure) {
  while (session.shown != figure) {
    session.showNext();
  }
}

void main() {
  late List<String> spoken;

  ColorGameSession startSession({
    List<Figure> figures = const [_blue, _red],
    int roundCount = 3,
  }) {
    return ColorGameSession(
      roundCount: roundCount,
      figures: figures,
      say: spoken.add,
      random: Random(1),
    );
  }

  setUp(() {
    spoken = [];
  });

  group('ColorGameSession', () {
    test('says which figure to find when the session starts', () {
      startSession(figures: const [_blue]);

      expect(spoken, ['Find blue']);
    });

    test('shows every figure once on the way through a round', () {
      final session = startSession(figures: const [_blue, _red, _green]);

      final shown = [session.shown];
      for (var swipe = 0; swipe < 2; swipe++) {
        session.showNext();
        shown.add(session.shown);
      }

      expect(shown, unorderedEquals(const [_blue, _red, _green]));
    });

    test('comes back to the first figure after the last one', () {
      final session = startSession(figures: const [_blue, _red, _green]);
      final first = session.shown;

      for (var swipe = 0; swipe < 3; swipe++) {
        session.showNext();
      }

      expect(session.shown, first);
    });

    test('goes back to the figure shown before', () {
      final session = startSession(figures: const [_blue, _red, _green]);
      final first = session.shown;
      session.showNext();

      session.showPrevious();

      expect(session.shown, first);
    });

    test('goes back from the first figure to the last one', () {
      final session = startSession(figures: const [_blue, _red, _green]);
      session.showNext();
      session.showNext();
      final last = session.shown;
      session.showNext();

      session.showPrevious();

      expect(session.shown, last);
    });

    test('says the number of the figure on the screen, never its name', () {
      final session = startSession(figures: const [_blue, _red, _green]);
      spoken.clear();

      session.showNext();
      session.showNext();
      session.showNext();
      session.showPrevious();

      expect(spoken, ['2', '3', '1', '3']);
    });

    test('says the figure to find again when asked', () {
      final session = startSession(figures: const [_blue]);
      session.showNext();

      session.repeatSought();

      expect(spoken.last, 'Find blue');
    });

    test('says that the figure locked in was right and asks for the next '
        'one', () {
      final session = startSession(figures: const [_blue], roundCount: 2);

      session.lockIn();

      expect(spoken.last, 'Right. Find blue');
    });

    test('says which figure was locked in when it was the wrong one', () {
      final session = startSession(figures: const [_blue, _red], roundCount: 2);
      final wrongFigure = session.sought == _blue ? _red : _blue;
      _show(session, wrongFigure);

      session.lockIn();

      expect(spoken.last, startsWith('Wrong. That was ${wrongFigure.name}. '));
    });

    test('starts the next round at its first figure', () {
      final session = startSession(figures: const [_blue, _red, _green]);
      session.showNext();
      session.showNext();
      session.lockIn();

      session.showNext();

      expect(spoken.last, '2');
    });

    test('keeps the figure asked for and the one locked in of every round', () {
      final session = startSession(figures: const [_blue, _red], roundCount: 2);
      final sought = session.sought;
      final wrongFigure = sought == _blue ? _red : _blue;
      _show(session, wrongFigure);

      session.lockIn();

      final round = session.rounds.single;
      expect(
        (round.sought, round.chosen, round.isRight),
        (sought, wrongFigure, false),
      );
    });

    test('finishes after the chosen number of rounds and says the result', () {
      final session = startSession(figures: const [_blue], roundCount: 2);
      session.lockIn();
      final wasFinishedAfterOneRound = session.isFinished;

      session.lockIn();

      expect(wasFinishedAfterOneRound, isFalse);
      expect(session.isFinished, isTrue);
      expect(spoken.last, 'Right. Session finished. Right 2. Wrong 0.');
    });

    test('counts a wrong answer in the result', () {
      final session = startSession(figures: const [_blue, _red], roundCount: 1);
      final wrongFigure = session.sought == _blue ? _red : _blue;
      _show(session, wrongFigure);

      session.lockIn();

      expect(spoken.last, endsWith('Session finished. Right 0. Wrong 1.'));
    });

    test('shows the figures in another order from round to round', () {
      const figures = [_blue, _red, _green, _yellow];
      final session = startSession(figures: figures, roundCount: 10);

      final orders = <String>{};
      for (var round = 0; round < 9; round++) {
        final order = [session.shown];
        for (var swipe = 1; swipe < figures.length; swipe++) {
          session.showNext();
          order.add(session.shown);
        }
        orders.add(order.join(' '));
        session.lockIn();
      }

      expect(orders.length, greaterThan(1));
    });

    test('asks for another figure from round to round', () {
      final session = startSession(
        figures: const [_blue, _red, _green, _yellow],
        roundCount: 10,
      );

      final sought = {session.sought};
      for (var round = 0; round < 9; round++) {
        session.lockIn();
        sought.add(session.sought);
      }

      expect(sought.length, greaterThan(1));
    });
  });

  group('figuresOf', () {
    test('makes a figure of every color when no shape is chosen', () {
      final figures = figuresOf(const [FigureColor.pink, FigureColor.gray], []);

      expect(figures.map((figure) => figure.name), ['pink', 'gray']);
    });

    test('pairs every color with every shape that is chosen', () {
      final figures = figuresOf(
        const [FigureColor.white, FigureColor.black],
        const [FigureShape.star, FigureShape.waves],
      );

      expect(figures.map((figure) => figure.name), [
        'white star',
        'white waves',
        'black star',
        'black waves',
      ]);
    });
  });
}
