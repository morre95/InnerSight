import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart' show CameraImage;
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:innersight_mobile/src/announcer.dart';
import 'package:innersight_mobile/src/cards.dart';
import 'package:innersight_mobile/src/color_classifier.dart';
import 'package:innersight_mobile/src/detector.dart';
import 'package:innersight_mobile/src/frame_prep.dart';
import 'package:innersight_mobile/src/recognition.dart';

class _FakeDetector implements CardDetector {
  _FakeDetector(this.detections);
  final List<Detection> detections;

  @override
  Future<List<Detection>> detect(
    PreparedFrame frame, {
    required double minConfidence,
  }) async => detections;
}

Uint8List _solidRgb(int width, int height, int r, int g, int b) {
  final bytes = Uint8List(width * height * 3);
  for (var i = 0; i < bytes.length; i += 3) {
    bytes[i] = r;
    bytes[i + 1] = g;
    bytes[i + 2] = b;
  }
  return bytes;
}

/// How much of the red, green and blue light is left in the bluish light of
/// a monitor.
const _bluishLight = (0.6, 0.6, 1.0);

/// A card of one color with a white field in its middle, as a number card has
/// its white oval, seen in [light].
Uint8List _numberCard(
  int r,
  int g,
  int b, {
  (double, double, double) light = (1.0, 1.0, 1.0),
  (double, double, double)? rightLight,
}) {
  const size = 100;
  final bytes = Uint8List(size * size * 3);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final isWhite = x >= 30 && x < 70 && y >= 30 && y < 70;
      final index = (y * size + x) * 3;
      final tint = x >= size ~/ 2 ? rightLight ?? light : light;
      bytes[index] = ((isWhite ? 255 : r) * tint.$1).round();
      bytes[index + 1] = ((isWhite ? 255 : g) * tint.$2).round();
      bytes[index + 2] = ((isWhite ? 255 : b) * tint.$3).round();
    }
  }
  return bytes;
}

CardColor _colorOf(Uint8List numberCard) =>
    classifyCardColor(rgbBytes: numberCard, imageWidth: 100, imageHeight: 100);

RecognizedCard _makeCard(
  CardColor color,
  String rank, {
  double confidence = 0.9,
}) {
  return RecognizedCard(
    detection: Detection(
      rank: rank,
      confidence: confidence,
      box: const Box(x1: 0, y1: 0, x2: 10, y2: 10),
    ),
    color: color,
  );
}

void main() {
  group('ModelConfig & CardFace wording', () {
    test(
      'loads exported model_config.json with valid ranks and spoken phrases',
      () {
        final raw = File('assets/models/model_config.json').readAsStringSync();
        final config = ModelConfig.fromJsonString(raw);

        expect(config.inputSize, 320);
        expect(config.ranks, ModelConfig.defaults().ranks);
        expect(config.ranks.first, '0');
        expect(config.ranks.contains('back'), isTrue);
        expect(config.ranks.every(config.spokenRanks.containsKey), isTrue);
      },
    );

    test('formats labels and spoken names identically to Python', () {
      expect(
        spokenName(const CardFace(color: CardColor.red, rank: '7')),
        'red seven',
      );
      expect(
        spokenName(const CardFace(color: CardColor.blue, rank: '+2')),
        'blue draw two',
      );
      expect(
        spokenName(const CardFace(color: CardColor.wild, rank: 'wild')),
        'wild',
      );
      expect(
        spokenName(const CardFace(color: CardColor.wild, rank: '+4')),
        'wild draw four',
      );
      expect(
        spokenName(const CardFace(color: CardColor.wild, rank: 'shuffle')),
        'wild shuffle',
      );
      expect(
        spokenName(const CardFace(color: CardColor.back, rank: 'back')),
        'card back',
      );
    });

    test('only a wild rank and the back have a color of their own', () {
      final config = ModelConfig.defaults();

      expect(config.fixedColor('wild'), CardColor.wild);
      expect(config.fixedColor('+4'), CardColor.wild);
      expect(config.fixedColor('back'), CardColor.back);
      expect(config.fixedColor('7'), isNull);
    });
  });

  group('HSV color classification', () {
    test('classifies red at both low hue and wrap-around high hue', () {
      expect(_colorOf(_numberCard(225, 25, 10)), CardColor.red);
      expect(_colorOf(_numberCard(230, 10, 80)), CardColor.red);
    });

    test('classifies yellow, green, and blue cards', () {
      expect(_colorOf(_numberCard(235, 215, 10)), CardColor.yellow);
      expect(_colorOf(_numberCard(20, 190, 40)), CardColor.green);
      expect(_colorOf(_numberCard(20, 70, 225)), CardColor.blue);
    });

    test('reads a red card in bluish light that tints its white blue', () {
      final card = _numberCard(225, 25, 10, light: _bluishLight);

      expect(_colorOf(card), CardColor.red);
    });

    test('reads a yellow card in bluish light that tints its white blue', () {
      final card = _numberCard(235, 215, 10, light: _bluishLight);

      expect(_colorOf(card), CardColor.yellow);
    });

    test(
      'separates yellow and green in warm light with a bright background',
      () {
        const warmLight = (0.40, 0.36, 0.296);
        final yellow = _numberCard(235, 215, 10, light: warmLight);
        final green = _numberCard(110, 130, 40, light: warmLight);
        // The top of the detector box includes a strip of bright ceiling.
        for (final card in [yellow, green]) {
          card.fillRange(0, 12 * 100 * 3, 255);
        }

        expect(_colorOf(yellow), CardColor.yellow);
        expect(_colorOf(green), CardColor.green);
      },
    );

    test('reads yellow when one side of the card is in shadow', () {
      final card = _numberCard(
        235,
        215,
        10,
        light: (0.40, 0.36, 0.296),
        rightLight: (0.60, 0.54, 0.444),
      );

      expect(_colorOf(card), CardColor.yellow);
    });

    test('can still use a white border when the middle is solid green', () {
      final card = _solidRgb(100, 100, 110, 130, 40);
      card.fillRange(0, 10 * 100 * 3, 255);
      card.fillRange(90 * 100 * 3, card.length, 255);

      expect(_colorOf(card), CardColor.green);
    });

    test('a warm background cannot give a gray card a color', () {
      final card = _solidRgb(100, 100, 115, 115, 115);
      card.setRange(0, 12 * 100 * 3, _solidRgb(100, 12, 255, 213, 135));

      expect(_colorOf(card), CardColor.unknown);
    });

    test('a bright edge cannot settle a split yellow and green reading', () {
      const dim = (0.5, 0.5, 0.5);
      final split = _numberCard(235, 215, 10, light: dim);
      final green = _numberCard(110, 130, 40, light: dim);
      split.setRange(50 * 100 * 3, split.length, green, 50 * 100 * 3);
      split.fillRange(0, 12 * 100 * 3, 255);

      expect(_colorOf(split), CardColor.unknown);
    });

    test('reads an olive card that is dark beside its white as green', () {
      expect(_colorOf(_numberCard(110, 130, 40)), CardColor.green);
    });

    test('reads an olive card that is as bright as its white as yellow', () {
      expect(_colorOf(_numberCard(200, 235, 20)), CardColor.yellow);
    });

    test('reads a yellow card that is dark beside its white as yellow', () {
      // Held close in front of a bright ceiling, the white in the box is the
      // ceiling, and the yellow is little more than half as bright.
      expect(_colorOf(_numberCard(145, 113, 10)), CardColor.yellow);
    });

    test('reads a card that is very dark in the hues of yellow as green', () {
      expect(_colorOf(_numberCard(77, 62, 5)), CardColor.green);
    });

    test('tells yellow from green in weak light by the white of the card', () {
      const weakLight = (0.5, 0.5, 0.5);

      expect(
        _colorOf(_numberCard(235, 215, 10, light: weakLight)),
        CardColor.yellow,
      );
      expect(
        _colorOf(_numberCard(110, 130, 40, light: weakLight)),
        CardColor.green,
      );
    });

    test('reads a card in light so weak that its white is dark', () {
      const weakLight = (0.2, 0.2, 0.2);

      expect(
        _colorOf(_numberCard(225, 25, 10, light: weakLight)),
        CardColor.red,
      );
    });

    test('reports unknown on low-saturation or 4-way split crops', () {
      final washedOut = _solidRgb(40, 40, 235, 235, 235);
      expect(
        classifyCardColor(rgbBytes: washedOut, imageWidth: 40, imageHeight: 40),
        CardColor.unknown,
      );

      final fourWay = Uint8List(40 * 40 * 3);
      for (var y = 0; y < 40; y++) {
        for (var x = 0; x < 40; x++) {
          final idx = (y * 40 + x) * 3;
          if (y < 20 && x < 20) {
            fourWay[idx] = 220;
          } else if (y < 20) {
            fourWay[idx] = 230;
            fourWay[idx + 1] = 210;
          } else if (x < 20) {
            fourWay[idx + 1] = 200;
          } else {
            fourWay[idx + 2] = 220;
          }
        }
      }
      expect(
        classifyCardColor(rgbBytes: fourWay, imageWidth: 40, imageHeight: 40),
        CardColor.unknown,
      );
    });

    test('ignores outer margin pixels outside the center 60% crop', () {
      // Blue outer border, green center 60%.
      final bytes = _solidRgb(100, 100, 0, 0, 230);
      for (var y = 20; y < 80; y++) {
        for (var x = 20; x < 80; x++) {
          final idx = (y * 100 + x) * 3;
          bytes[idx] = 0;
          bytes[idx + 1] = 200;
          bytes[idx + 2] = 0;
        }
      }
      expect(
        classifyCardColor(rgbBytes: bytes, imageWidth: 100, imageHeight: 100),
        CardColor.green,
      );
    });
  });

  group('CardAnnouncer', () {
    final redSeven = _makeCard(CardColor.red, '7');
    final blueSkip = _makeCard(CardColor.blue, 'skip');
    final unreadableSeven = _makeCard(CardColor.unknown, '7');
    final redSevenTooClose = RecognizedCard(
      detection: redSeven.detection,
      color: redSeven.color,
      isTooClose: true,
    );

    RecognizedCard cutOff(RecognizedCard card, CardMove neededMove) {
      return RecognizedCard(
        detection: card.detection,
        color: card.color,
        neededMove: neededMove,
      );
    }

    void show(CardAnnouncer announcer, List<RecognizedCard> cards, int frames) {
      for (var i = 0; i < frames; i++) {
        announcer.observe(cards);
      }
    }

    test('announces once settled for 5 frames and does not repeat', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [redSeven], stableFrameCount - 1);
      expect(spoken, isEmpty);

      announcer.observe([redSeven]);
      expect(spoken, ['red seven']);

      show(announcer, [redSeven], stableFrameCount * 5);
      expect(spoken, ['red seven']);
    });

    test('ignores brief dropout but re-announces after full removal', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [redSeven], stableFrameCount);
      show(announcer, const [], stableFrameCount - 1);
      show(announcer, [redSeven], stableFrameCount);
      expect(spoken, ['red seven']);

      show(announcer, const [], stableFrameCount);
      show(announcer, [redSeven], stableFrameCount);
      expect(spoken, ['red seven', 'red seven']);
    });

    test('does not announce a card whose color could not be read', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [unreadableSeven], stableFrameCount * 3);

      expect(spoken, isEmpty);
    });

    test('announces a card once its color is read after unreadable frames', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [unreadableSeven], stableFrameCount);

      for (var i = 0; i < stableFrameCount; i++) {
        show(announcer, [redSeven], 1);
        show(announcer, [unreadableSeven], 1);
      }

      expect(spoken, ['red seven']);
    });

    test('does not take a card for gone while its color cannot be read', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [unreadableSeven], stableFrameCount);
      show(announcer, [redSeven], stableFrameCount);

      expect(spoken, ['red seven']);
    });

    test('says the card and that it is too close when it settles too '
        'close', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [redSevenTooClose], stableFrameCount);

      expect(spoken, ['red seven. Too close']);
    });

    test('says the card again with the warning when it is moved too '
        'close', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [redSevenTooClose], stableFrameCount);

      expect(spoken, ['red seven', 'red seven. Too close']);
    });

    test('warns once while the card stays too close, and again the next '
        'time', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [redSevenTooClose], stableFrameCount * 5);
      show(announcer, [redSeven], stableFrameCount);
      show(announcer, [redSevenTooClose], stableFrameCount);

      expect(spoken, ['red seven. Too close', 'red seven. Too close']);
    });

    test('does not warn about a card that is too close for a moment', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [redSevenTooClose], stableFrameCount - 1);
      show(announcer, [redSeven], stableFrameCount);

      expect(spoken, ['red seven']);
    });

    test('warns without a name when the card too close could not be '
        'read', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      final unreadableAndTooClose = RecognizedCard(
        detection: unreadableSeven.detection,
        color: unreadableSeven.color,
        isTooClose: true,
      );

      show(announcer, [unreadableAndTooClose], stableFrameCount);

      expect(spoken, ['Too close']);
    });

    test('says only the card when it can be told though it is cut off at '
        'an edge', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [cutOff(redSeven, CardMove.left)], stableFrameCount * 5);

      expect(spoken, ['red seven']);
    });

    test('says nothing when a card that was told drifts to an edge', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [cutOff(redSeven, CardMove.left)], stableFrameCount * 5);

      expect(spoken, ['red seven']);
    });

    test('says the move when the card cut off cannot be read', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [cutOff(unreadableSeven, CardMove.up)], stableFrameCount);

      expect(spoken, ['Move up']);
    });

    test('says the move when the card cut off is read as another card in '
        'every frame', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      for (var i = 0; i < stableFrameCount; i++) {
        announcer.observe([
          cutOff(i.isEven ? redSeven : blueSkip, CardMove.left),
        ]);
      }

      expect(spoken, ['Move left']);
    });

    test('says the move once while the card stays cut off, then the card '
        'when it comes into view', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [
        cutOff(unreadableSeven, CardMove.left),
      ], stableFrameCount * 5);
      show(announcer, [redSeven], stableFrameCount);

      expect(spoken, ['Move left', 'red seven']);
    });

    test('says the new move when the card is cut off at another edge', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [
        cutOff(unreadableSeven, CardMove.left),
      ], stableFrameCount);

      show(announcer, [
        cutOff(unreadableSeven, CardMove.down),
      ], stableFrameCount);

      expect(spoken, ['Move left', 'Move down']);
    });

    test('says the card again with the move when it can no longer be read '
        'at an edge', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [
        cutOff(unreadableSeven, CardMove.left),
      ], stableFrameCount);

      expect(spoken, ['red seven', 'red seven. Move left']);
    });

    test('does not say the move of a card unreadable at an edge for a '
        'moment', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);
      show(announcer, [redSeven], stableFrameCount);

      show(announcer, [
        cutOff(unreadableSeven, CardMove.left),
      ], stableFrameCount - 1);
      show(announcer, [redSeven], stableFrameCount);

      expect(spoken, ['red seven']);
    });

    test('announces replacement card and picks highest confidence card', () {
      final spoken = <String>[];
      final announcer = CardAnnouncer(say: spoken.add);

      show(announcer, [redSeven], stableFrameCount);
      show(announcer, [blueSkip], stableFrameCount);
      expect(spoken, ['red seven', 'blue skip']);

      final faint = _makeCard(CardColor.green, '2', confidence: 0.52);
      final strong = _makeCard(CardColor.yellow, 'reverse', confidence: 0.94);
      show(announcer, [faint, strong], stableFrameCount);
      expect(spoken.last, 'yellow reverse');
    });
  });

  test('reads one card in portrait pixels and rejects a weak reading', () {
    final config = ModelConfig.defaults();
    final scores = List<double>.filled(config.ranks.length, 0);
    scores[config.ranks.indexOf('7')] = 0.75;
    // A 480 × 640 portrait frame fits into 320 × 320 with 40 pixels on each side.
    List<Detection> read(double threshold) => decodeCardOutput(
      rawOutput: [140, 150, 50, 80, ...scores],
      ranks: config.ranks,
      minConfidence: threshold,
      letterboxScale: 0.5,
      padLeft: 40,
      padTop: 0,
      imageWidth: 480,
      imageHeight: 640,
    );

    final card = read(0.75).single;
    expect(card.rank, '7');
    expect(card.confidence, 0.75);
    expect(card.box, const Box(x1: 150, y1: 220, x2: 250, y2: 380));
    expect(read(0.76), isEmpty);
  });

  group('Recognition & Frame preparation', () {
    test('maps back and wild directly and reads suit colors per box', () async {
      final config = ModelConfig.defaults();
      const width = 400;
      const height = 200;
      final rgb = Uint8List(width * height * 3);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final idx = (y * width + x) * 3;
          if (x < 200) {
            rgb[idx] = 220; // Red left half
          } else {
            rgb[idx + 2] = 220; // Blue right half
          }
        }
      }

      final frame = PreparedFrame(
        rgbBytes: rgb,
        uprightWidth: width,
        uprightHeight: height,
        inputTensor: Float32List(3 * 16 * 16),
        inputSize: 16,
        letterboxScale: 1.0,
        padLeft: 0,
        padTop: 0,
      );

      final detector = _FakeDetector(const [
        Detection(
          rank: '7',
          confidence: 0.9,
          box: Box(x1: 0, y1: 0, x2: 200, y2: 200),
        ),
        Detection(
          rank: 'skip',
          confidence: 0.85,
          box: Box(x1: 200, y1: 0, x2: 400, y2: 200),
        ),
        Detection(
          rank: 'back',
          confidence: 0.88,
          box: Box(x1: 0, y1: 0, x2: 200, y2: 200),
        ),
        Detection(
          rank: 'shuffle',
          confidence: 0.86,
          box: Box(x1: 0, y1: 0, x2: 200, y2: 200),
        ),
      ]);

      final cards = await recognizeCards(
        frame,
        detector,
        config,
        minConfidence: 0.5,
        isFacingPlayer: false,
      );
      expect(cards.map((c) => c.label).toList(), [
        'red 7',
        'blue skip',
        'back',
        'wild shuffle',
      ]);
    });

    test('finds a card too close when it is as tall or as wide as the '
        'frame', () async {
      final frame = PreparedFrame(
        rgbBytes: _solidRgb(400, 200, 220, 0, 0),
        uprightWidth: 400,
        uprightHeight: 200,
        inputTensor: Float32List(0),
        inputSize: 16,
        letterboxScale: 1.0,
        padLeft: 0,
        padTop: 0,
      );
      Detection sevenIn(Box box) =>
          Detection(rank: '7', confidence: 0.9, box: box);
      final detector = _FakeDetector([
        sevenIn(const Box(x1: 0, y1: 0, x2: 150, y2: 200)),
        sevenIn(const Box(x1: 0, y1: 50, x2: 400, y2: 150)),
        sevenIn(const Box(x1: 10, y1: 10, x2: 130, y2: 190)),
      ]);

      final cards = await recognizeCards(
        frame,
        detector,
        ModelConfig.defaults(),
        minConfidence: 0.5,
        isFacingPlayer: false,
      );

      expect(cards.map((card) => card.isTooClose), [true, true, false]);
    });

    group('the move a card needs', () {
      /// The move found for a seven in [box] of a frame 400 wide and 200 high.
      Future<CardMove?> neededMove(
        Box box, {
        bool isFacingPlayer = true,
      }) async {
        final frame = PreparedFrame(
          rgbBytes: _solidRgb(400, 200, 220, 0, 0),
          uprightWidth: 400,
          uprightHeight: 200,
          inputTensor: Float32List(0),
          inputSize: 16,
          letterboxScale: 1.0,
          padLeft: 0,
          padTop: 0,
        );
        final cards = await recognizeCards(
          frame,
          _FakeDetector([Detection(rank: '7', confidence: 0.9, box: box)]),
          ModelConfig.defaults(),
          minConfidence: 0.5,
          isFacingPlayer: isFacingPlayer,
        );
        return cards.single.neededMove;
      }

      test('is none for a card wholly in view', () async {
        const box = Box(x1: 150, y1: 40, x2: 250, y2: 160);

        expect(await neededMove(box), isNull);
      });

      test('is to the player\'s left for a card cut off at the left of the '
          'frame of a camera facing the player', () async {
        const box = Box(x1: 0, y1: 40, x2: 100, y2: 160);

        expect(await neededMove(box), CardMove.left);
      });

      test('is to the player\'s right for a card cut off at the right of '
          'the frame of a camera facing the player', () async {
        const box = Box(x1: 300, y1: 40, x2: 400, y2: 160);

        expect(await neededMove(box), CardMove.right);
      });

      test('is the other way for a camera facing away from the '
          'player', () async {
        const box = Box(x1: 0, y1: 40, x2: 100, y2: 160);

        expect(await neededMove(box, isFacingPlayer: false), CardMove.right);
      });

      test('is down for a card cut off at the top', () async {
        const box = Box(x1: 150, y1: 0, x2: 250, y2: 120);

        expect(await neededMove(box), CardMove.down);
      });

      test('is up for a card cut off at the bottom', () async {
        const box = Box(x1: 150, y1: 80, x2: 250, y2: 200);

        expect(await neededMove(box), CardMove.up);
      });

      test('is to the side first for a card cut off at a corner', () async {
        const box = Box(x1: 0, y1: 0, x2: 100, y2: 120);

        expect(await neededMove(box), CardMove.left);
      });

      test('is found for a card that only comes near the edge', () async {
        const box = Box(x1: 4, y1: 40, x2: 100, y2: 160);

        expect(await neededMove(box), CardMove.left);
      });

      test('is none for a card too close', () async {
        const box = Box(x1: 100, y1: 0, x2: 300, y2: 200);

        expect(await neededMove(box), isNull);
      });
    });

    test('rotates 90-degree sensor frame and pads letterbox with 114/255', () {
      // Raw 4x2 BGRA frame rotated 90 degrees CW -> upright 2x4.
      final bgra = Uint8List(4 * 2 * 4);
      for (var i = 0; i < bgra.length; i += 4) {
        bgra[i] = 0; // B
        bgra[i + 1] = 0; // G
        bgra[i + 2] = 255; // R
        bgra[i + 3] = 255; // A
      }
      final raw = RawCameraFrame(
        width: 4,
        height: 2,
        format: RawPixelFormat.bgra8888,
        planes: [RawPlaneData(bytes: bgra, bytesPerRow: 16, bytesPerPixel: 4)],
      );

      final prepared = prepareFrameSync(
        raw,
        sensorOrientation: 90,
        inputSize: 8,
      );
      expect(prepared.uprightWidth, 2);
      expect(prepared.uprightHeight, 4);
      expect(prepared.letterboxScale, 2.0);
      expect(prepared.padLeft, 2);
      expect(prepared.padTop, 0);
      // Left letterbox padding column (x=0, y=0) has gray 114/255.
      expect(prepared.inputTensor[0], closeTo(114.0 / 255.0, 1e-5));
      // Center unpadded pixel (x=3, y=1) has red channel = 1.0, green = 0.0.
      expect(prepared.inputTensor[1 * 8 + 3], closeTo(1.0, 1e-5));
      expect(prepared.inputTensor[64 + 1 * 8 + 3], closeTo(0.0, 1e-5));
    });

    test('keeps the color channels of browser RGBA camera frames', () async {
      final image = CameraImage.fromPlatformInterface(
        CameraImageData(
          format: const CameraImageFormat(
            ImageFormatGroup.unknown,
            raw: 'rgba8888',
          ),
          width: 2,
          height: 1,
          planes: [
            CameraImagePlane(
              bytes: Uint8List.fromList([255, 0, 0, 255, 0, 0, 255, 255]),
              bytesPerRow: 8,
              bytesPerPixel: 4,
            ),
          ],
        ),
      );

      final prepared = await prepareCameraFrame(
        image,
        sensorOrientation: 0,
        inputSize: 2,
      );

      expect(prepared.rgbBytes, [255, 0, 0, 0, 0, 255]);
    });
  });
}
