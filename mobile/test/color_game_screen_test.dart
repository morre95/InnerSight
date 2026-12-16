import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:innersight_mobile/src/color_game.dart';
import 'package:innersight_mobile/src/color_game_screen.dart';
import 'package:innersight_mobile/src/color_game_setup_screen.dart';
import 'package:innersight_mobile/src/color_result_board.dart';
import 'package:innersight_mobile/src/figure_view.dart';

const _white = Figure(FigureColor.white);
const _black = Figure(FigureColor.black);
const _gray = Figure(FigureColor.gray);

/// The painters of the shapes that are shown.
Iterable<ShapePainter> _findShapePainters() {
  return find
      .byType(CustomPaint)
      .evaluate()
      .map((element) => (element.widget as CustomPaint).painter)
      .whereType<ShapePainter>();
}

/// The figure on the screen of the game.
Figure _shownFigure(WidgetTester tester) {
  return tester.widget<FigureView>(find.byType(FigureView)).figure;
}

Future<void> _swipe(WidgetTester tester, Offset offset) async {
  await tester.drag(find.byType(FigureView), offset);
  await tester.pumpAndSettle();
}

Future<void> _doubleTap(WidgetTester tester) async {
  await tester.tap(find.byType(FigureView));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.tap(find.byType(FigureView));
  await tester.pumpAndSettle();
}

Future<void> _pressKey(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  /// What the voice of the phone was asked to say.
  late List<String> spoken;

  setUp(() {
    spoken = [];
  });

  /// Stands in for the voice of the phone, and keeps what it is asked to say.
  void catchSpeech(WidgetTester tester) {
    const channel = MethodChannel('flutter_tts');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'speak') spoken.add(call.arguments as String);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  group('ColorGameScreen', () {
    Future<void> openGame(
      WidgetTester tester, {
      List<Figure> figures = const [_white],
      int roundCount = 2,
    }) async {
      catchSpeech(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: ColorGameScreen(roundCount: roundCount, figures: figures),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('fills the whole screen with the figure being shown', (
      tester,
    ) async {
      await openGame(tester);

      expect(_shownFigure(tester), _white);
      expect(
        tester.getSize(find.byType(FigureView)),
        tester.getSize(find.byType(MaterialApp)),
      );
    });

    testWidgets('asks aloud for the figure to find', (tester) async {
      await openGame(tester);

      expect(spoken, ['Find white']);
    });

    testWidgets('shows the next figure after a swipe from right to left', (
      tester,
    ) async {
      await openGame(tester, figures: const [_white, _black, _gray]);
      final firstFigure = _shownFigure(tester);

      await _swipe(tester, const Offset(-200, 0));

      expect(_shownFigure(tester), isNot(firstFigure));
      expect(spoken.last, '2');
    });

    testWidgets('goes back a figure after a swipe from left to right', (
      tester,
    ) async {
      await openGame(tester, figures: const [_white, _black, _gray]);

      await _swipe(tester, const Offset(200, 0));

      expect(spoken.last, '3');
    });

    testWidgets('says the figure to find again after a swipe up', (
      tester,
    ) async {
      await openGame(tester);
      await _swipe(tester, const Offset(-200, 0));

      await _swipe(tester, const Offset(0, -200));

      expect(spoken, ['Find white', '1', 'Find white']);
    });

    testWidgets('does nothing after a swipe down', (tester) async {
      await openGame(tester);

      await _swipe(tester, const Offset(0, 200));

      expect(spoken, ['Find white']);
    });

    testWidgets('locks in the figure on the screen after a double-tap', (
      tester,
    ) async {
      await openGame(tester);

      await _doubleTap(tester);

      expect(spoken.last, 'Right. Find white');
    });

    testWidgets('shows the result once the last round is locked in', (
      tester,
    ) async {
      await openGame(tester, roundCount: 1);

      await _doubleTap(tester);

      expect(find.text('Session result: 1 round'), findsOneWidget);
      expect(spoken.last, 'Right. Session finished. Right 1. Wrong 0.');
    });

    testWidgets('shows the result of the rounds played when the session is '
        'ended early', (tester) async {
      await openGame(tester, roundCount: 5);
      await _doubleTap(tester);

      await tester.longPress(find.byType(FigureView));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End the session'));
      await tester.pumpAndSettle();

      expect(find.text('Session result: 1 round'), findsOneWidget);
    });

    testWidgets('goes on with the round when the controls are dismissed', (
      tester,
    ) async {
      await openGame(tester, roundCount: 5);

      await tester.longPress(find.byType(FigureView));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep playing'));
      await tester.pumpAndSettle();
      await _doubleTap(tester);

      expect(spoken.last, 'Right. Find white');
    });

    testWidgets('leaves the game when it is ended before a round is locked '
        'in', (tester) async {
      catchSpeech(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      const ColorGameScreen(roundCount: 5, figures: [_white]),
                ),
              ),
              child: const Text('Open the game'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open the game'));
      await tester.pumpAndSettle();

      await tester.longPress(find.byType(FigureView));
      await tester.pumpAndSettle();
      await tester.tap(find.text('End the session'));
      await tester.pumpAndSettle();

      expect(find.text('Open the game'), findsOneWidget);
      expect(find.byType(FigureView), findsNothing);
    });

    testWidgets('goes on a figure with the right arrow key and back with '
        'the left one', (tester) async {
      await openGame(tester, figures: const [_white, _black, _gray]);

      await _pressKey(tester, LogicalKeyboardKey.arrowRight);
      await _pressKey(tester, LogicalKeyboardKey.arrowRight);
      await _pressKey(tester, LogicalKeyboardKey.arrowLeft);

      expect(spoken.skip(1), ['2', '3', '2']);
    });

    testWidgets('says the figure to find again with the up arrow key', (
      tester,
    ) async {
      await openGame(tester);

      await _pressKey(tester, LogicalKeyboardKey.arrowUp);

      expect(spoken, ['Find white', 'Find white']);
    });

    testWidgets('locks in the figure on the screen with Space', (tester) async {
      await openGame(tester);

      await _pressKey(tester, LogicalKeyboardKey.space);

      expect(spoken.last, 'Right. Find white');
    });
  });

  group('ColorGameSetupScreen', () {
    Future<void> openSetup(WidgetTester tester) async {
      catchSpeech(tester);
      await tester.pumpWidget(const MaterialApp(home: ColorGameSetupScreen()));
    }

    /// The names on the chips that are chosen.
    List<String> chosenChips(WidgetTester tester) {
      return [
        for (final chip in tester.widgetList<FilterChip>(
          find.byType(FilterChip),
        ))
          if (chip.selected) (chip.label as Text).data!,
      ];
    }

    ButtonStyleButton startButton(WidgetTester tester) {
      return tester.widget(
        find.ancestor(
          of: find.text('Start game'),
          matching: find.byWidgetPredicate((widget) => widget is FilledButton),
        ),
      );
    }

    Future<void> tapChip(WidgetTester tester, String name) async {
      final chip = find.widgetWithText(FilterChip, name);
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pump();
    }

    testWidgets('offers every color and shape to play with', (tester) async {
      await openSetup(tester);

      final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
      expect(chips.map((chip) => (chip.label as Text).data), [
        ...['blue', 'red', 'yellow', 'green', 'orange'],
        ...['pink', 'gray', 'white', 'black'],
        ...['circle', 'square', 'triangle', 'star', 'cross', 'heart', 'waves'],
      ]);
    });

    testWidgets('starts out with ten rounds of four colors without shapes', (
      tester,
    ) async {
      await openSetup(tester);

      expect(find.text('10 rounds'), findsOneWidget);
      expect(chosenChips(tester), ['blue', 'red', 'yellow', 'green']);
    });

    testWidgets('tells how many screens a round has with the colors and '
        'shapes chosen', (tester) async {
      await openSetup(tester);
      await tapChip(tester, 'pink');
      await tapChip(tester, 'star');
      await tapChip(tester, 'heart');

      expect(
        find.text('Each round has 10 screens to go through.'),
        findsOneWidget,
      );
    });

    testWidgets('offers no game with a single color to show', (tester) async {
      await openSetup(tester);

      for (final color in ['blue', 'red', 'yellow']) {
        await tapChip(tester, color);
      }

      expect(chosenChips(tester), ['green']);
      expect(startButton(tester).enabled, isFalse);
      expect(
        find.text('Choose at least two colors, or one color and two shapes.'),
        findsOneWidget,
      );
    });

    testWidgets('offers a game with a single color in two shapes', (
      tester,
    ) async {
      await openSetup(tester);
      for (final color in ['blue', 'red', 'yellow']) {
        await tapChip(tester, color);
      }

      await tapChip(tester, 'circle');
      await tapChip(tester, 'cross');

      expect(startButton(tester).enabled, isTrue);
    });

    testWidgets('plays with the colors and shapes that are chosen', (
      tester,
    ) async {
      await openSetup(tester);
      for (final color in ['blue', 'red', 'yellow', 'green', 'white']) {
        await tapChip(tester, color);
      }
      await tapChip(tester, 'star');
      await tapChip(tester, 'heart');

      await tester.tap(find.text('Start game'));
      await tester.pumpAndSettle();
      final shown = {_shownFigure(tester).name};
      await _swipe(tester, const Offset(-200, 0));
      shown.add(_shownFigure(tester).name);
      await _swipe(tester, const Offset(-200, 0));
      shown.add(_shownFigure(tester).name);

      expect(shown, {'white star', 'white heart'});
    });

    testWidgets('plays the number of rounds that is chosen', (tester) async {
      await openSetup(tester);
      await tapChip(tester, 'red');
      await tapChip(tester, 'yellow');
      await tapChip(tester, 'green');
      await tapChip(tester, 'circle');
      await tapChip(tester, 'cross');

      await tester.drag(find.byType(Slider), const Offset(-1000, 0));
      await tester.pump();
      await tester.tap(find.text('Start game'));
      await tester.pumpAndSettle();
      await _doubleTap(tester);

      expect(find.text('Session result: 1 round'), findsOneWidget);
    });
  });

  group('ColorResultBoard', () {
    testWidgets('shows how many rounds were right and what every round '
        'asked for', (tester) async {
      const rounds = [
        FigureRound(sought: _white, chosen: _white),
        FigureRound(
          sought: Figure(FigureColor.blue, FigureShape.star),
          chosen: _gray,
        ),
        FigureRound(sought: _black, chosen: _black),
        FigureRound(sought: _gray, chosen: _gray),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ColorResultBoard(rounds: rounds, onDone: () {}),
          ),
        ),
      );

      expect(find.text('Session result: 4 rounds'), findsOneWidget);
      expect(find.text('3   75%'), findsOneWidget);
      expect(find.text('1   25%'), findsOneWidget);
      expect(find.text('blue star'), findsOneWidget);
      expect(find.text('Locked in gray'), findsOneWidget);
    });
  });

  group('FigureView', () {
    Future<void> showFigure(WidgetTester tester, Figure figure) {
      return tester.pumpWidget(MaterialApp(home: FigureView(figure: figure)));
    }

    /// The box that colors the room of the figure.
    Finder findColoredRoom() {
      return find.descendant(
        of: find.byType(FigureView),
        matching: find.byType(ColoredBox),
      );
    }

    testWidgets('fills all of its room with the color of the figure', (
      tester,
    ) async {
      await showFigure(tester, const Figure(FigureColor.white));

      final room = findColoredRoom();
      expect(tester.widget<ColoredBox>(room).color, const Color(0xFFFFFFFF));
      expect(tester.getSize(room), tester.getSize(find.byType(MaterialApp)));
    });

    testWidgets('shows no shape for a figure without one', (tester) async {
      await showFigure(tester, const Figure(FigureColor.white));

      expect(_findShapePainters(), isEmpty);
    });

    testWidgets('shows the shape of a figure in the middle of its room', (
      tester,
    ) async {
      await showFigure(
        tester,
        const Figure(FigureColor.white, FigureShape.star),
      );

      final shape = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is ShapePainter,
      );
      expect(_findShapePainters().single.shape, FigureShape.star);
      expect(tester.getCenter(shape), tester.getCenter(findColoredRoom()));
    });

    testWidgets('draws the shape in black on a light color', (tester) async {
      await showFigure(
        tester,
        const Figure(FigureColor.yellow, FigureShape.circle),
      );

      expect(_findShapePainters().single.color, const Color(0xFF000000));
    });

    testWidgets('draws the shape in white on a dark color', (tester) async {
      await showFigure(
        tester,
        const Figure(FigureColor.blue, FigureShape.circle),
      );

      expect(_findShapePainters().single.color, const Color(0xFFFFFFFF));
    });
  });
}
