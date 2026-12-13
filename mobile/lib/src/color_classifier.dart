import 'dart:math' as math;
import 'dart:typed_data';

import 'cards.dart';

const int minSaturation = 70;

/// A pixel darker than this share of the white of the card is black, not
/// colored. Measuring against the white keeps the color of a card in weak
/// light from counting as black.
const double minBrightness = 0.25;
const double centerFraction = 0.6;
const double minColoredFraction = 0.05;
const double minDominantShare = 0.6;

/// The white of the card is taken from the brightest pixels: in each color
/// channel, the level that this share of the sampled region stays below.
const double whitePercentile = 0.9;

/// The phone camera shows a yellow card and a green card in nearly the same
/// olive hues, most of all when it is out of focus. In these hues the
/// brightness tells them apart: yellow is nearly as bright as the white of the
/// card, green much darker. How bright yellow has to be depends on the hue
/// ([_minYellowBrightnessAt]).
const int yellowOrGreenHueStart = 22;
const int yellowOrGreenHueEnd = 48;

/// In the olive hues a pixel is yellow when it is at least this bright,
/// as a share of the white of the card.
const double minYellowBrightness = 0.8;

/// The olive hues nearest yellow need less brightness to be yellow. A yellow
/// card held close in front of a bright ceiling is dark beside the white of
/// its box, which is then the ceiling, but it keeps its hue. A green card
/// seldom has these hues, and where it has, it is darker still. The limit
/// rises evenly from this share at [yellowOrGreenHueStart] to
/// [minYellowBrightness] at [fullYellowBrightnessHue]. Measured with
/// `tool/measure_color_reading.dart` on `datasets/phone-cards`.
const double minYellowBrightnessNearYellow = 0.4;
const int fullYellowBrightnessHue = 34;

/// Classifies the suit color of a UNO card from a packed RGB image and optional [box].
///
/// Hue is OpenCV-scaled and runs in `0..179`. The tint of the light is removed first, as in
/// `classify_card_color` in `src/innersight/color.py`. The hue ranges and thresholds are tuned
/// for the phone camera and differ on purpose from the ones there, which are tuned for a
/// webcam (docs/adr/0001).
CardColor classifyCardColor({
  required Uint8List rgbBytes,
  required int imageWidth,
  required int imageHeight,
  Box? box,
}) {
  if (imageWidth <= 0 || imageHeight <= 0) {
    return CardColor.unknown;
  }

  final x1 = (box?.x1 ?? 0).clamp(0, imageWidth);
  final y1 = (box?.y1 ?? 0).clamp(0, imageHeight);
  final x2 = (box?.x2 ?? imageWidth).clamp(0, imageWidth);
  final y2 = (box?.y2 ?? imageHeight).clamp(0, imageHeight);

  final cropWidth = x2 - x1;
  final cropHeight = y2 - y1;
  if (cropWidth <= 0 || cropHeight <= 0) {
    return CardColor.unknown;
  }

  final marginY = (cropHeight * (1.0 - centerFraction) / 2.0).round();
  final marginX = (cropWidth * (1.0 - centerFraction) / 2.0).round();

  var centerX1 = x1 + marginX;
  var centerX2 = x2 - marginX;
  var centerY1 = y1 + marginY;
  var centerY2 = y2 - marginY;
  if (centerX2 <= centerX1) {
    centerX1 = x1;
    centerX2 = x2;
  }
  if (centerY2 <= centerY1) {
    centerY1 = y1;
    centerY2 = y2;
  }

  final center = Box(x1: centerX1, y1: centerY1, x2: centerX2, y2: centerY2);
  // The white print in the middle shares the light on the colored ink. A
  // bright ceiling at the edge of the box can make yellow look dark green.
  final color = _readCenter(rgbBytes, imageWidth, center, whiteFrom: center);
  if (color != null) return color;

  // A solid patch without white print can lose its color during balancing.
  // Only then try the white border. A split vote stays unknown.
  final card = Box(x1: x1, y1: y1, x2: x2, y2: y2);
  if (card == center) return CardColor.unknown;
  return _readCenter(rgbBytes, imageWidth, center, whiteFrom: card) ??
      CardColor.unknown;
}

/// Returns null only when the white reference may be solid colored ink.
CardColor? _readCenter(
  Uint8List rgbBytes,
  int imageWidth,
  Box center, {
  required Box whiteFrom,
}) {
  final totalPixels = center.width * center.height;
  var coloredPixels = 0;
  var redCount = 0;
  var yellowCount = 0;
  var greenCount = 0;
  var blueCount = 0;

  final (red, green, blue) = _estimateWhite(rgbBytes, imageWidth, whiteFrom);
  final whiteLevel = math.max(red, math.max(green, blue));
  final redGain = whiteLevel / math.max(red, 1);
  final greenGain = whiteLevel / math.max(green, 1);
  final blueGain = whiteLevel / math.max(blue, 1);
  final minColoredValue = minBrightness * whiteLevel;
  final rowStride = imageWidth * 3;
  for (var y = center.y1; y < center.y2; y++) {
    final rowOffset = y * rowStride;
    for (var x = center.x1; x < center.x2; x++) {
      final offset = rowOffset + x * 3;
      final (hue, sat, val) = rgbToOpenCvHsv(
        math.min(255, (rgbBytes[offset] * redGain).round()),
        math.min(255, (rgbBytes[offset + 1] * greenGain).round()),
        math.min(255, (rgbBytes[offset + 2] * blueGain).round()),
      );
      if (sat < minSaturation || val < minColoredValue) {
        continue;
      }
      coloredPixels++;
      if ((hue >= 0 && hue < 12) || (hue >= 160 && hue < 180)) {
        redCount++;
      } else if (hue >= 12 && hue < yellowOrGreenHueStart) {
        yellowCount++;
      } else if (hue >= yellowOrGreenHueStart && hue < yellowOrGreenHueEnd) {
        if (val >= _minYellowBrightnessAt(hue) * whiteLevel) {
          yellowCount++;
        } else {
          greenCount++;
        }
      } else if (hue >= yellowOrGreenHueEnd && hue < 90) {
        greenCount++;
      } else if (hue >= 90 && hue < 140) {
        blueCount++;
      }
    }
  }

  if (coloredPixels < minColoredFraction * totalPixels) {
    // If the reference was already neutral, a different light at the edge
    // could give a washed-out card a spurious color.
    final (_, saturation, _) = rgbToOpenCvHsv(red, green, blue);
    return saturation >= minSaturation ? null : CardColor.unknown;
  }

  final counts = <CardColor, int>{
    CardColor.red: redCount,
    CardColor.yellow: yellowCount,
    CardColor.green: greenCount,
    CardColor.blue: blueCount,
  };

  var dominantColor = CardColor.red;
  var dominantCount = -1;
  for (final entry in counts.entries) {
    if (entry.value > dominantCount) {
      dominantCount = entry.value;
      dominantColor = entry.key;
    }
  }

  if (dominantCount < minDominantShare * coloredPixels) {
    return CardColor.unknown;
  }
  return dominantColor;
}

/// How bright a pixel of the olive [hue] has to be to count as yellow, as a
/// share of the white of the card.
double _minYellowBrightnessAt(int hue) {
  if (hue >= fullYellowBrightnessHue) {
    return minYellowBrightness;
  }
  final rise =
      (hue - yellowOrGreenHueStart) /
      (fullYellowBrightnessHue - yellowOrGreenHueStart);
  return minYellowBrightnessNearYellow +
      (minYellowBrightness - minYellowBrightnessNearYellow) * rise;
}

/// Estimates the RGB of white print in [region] under the current light.
(int, int, int) _estimateWhite(Uint8List rgbBytes, int imageWidth, Box region) {
  final levelCounts = [
    for (var channel = 0; channel < 3; channel++) List<int>.filled(256, 0),
  ];
  for (var y = region.y1; y < region.y2; y++) {
    var offset = (y * imageWidth + region.x1) * 3;
    for (var x = region.x1; x < region.x2; x++) {
      levelCounts[0][rgbBytes[offset]]++;
      levelCounts[1][rgbBytes[offset + 1]]++;
      levelCounts[2][rgbBytes[offset + 2]]++;
      offset += 3;
    }
  }

  final pixelsBelowWhite = (region.width * region.height * whitePercentile)
      .floor();
  return (
    _levelAbove(levelCounts[0], pixelsBelowWhite),
    _levelAbove(levelCounts[1], pixelsBelowWhite),
    _levelAbove(levelCounts[2], pixelsBelowWhite),
  );
}

/// The lowest level that more than [pixelCount] pixels are at or below.
int _levelAbove(List<int> levelCounts, int pixelCount) {
  var seen = 0;
  for (var level = 0; level < levelCounts.length; level++) {
    seen += levelCounts[level];
    if (seen > pixelCount) {
      return level;
    }
  }
  return levelCounts.length - 1;
}

/// Converts 8-bit RGB (`0..255`) into OpenCV 8-bit HSV (`H: 0..179, S: 0..255, V: 0..255`).
(int, int, int) rgbToOpenCvHsv(int r, int g, int b) {
  final vmax = math.max(r, math.max(g, b));
  final vmin = math.min(r, math.min(g, b));
  final diff = vmax - vmin;

  final value = vmax;
  final saturation = vmax == 0 ? 0 : ((diff * 255 + (vmax >> 1)) ~/ vmax);
  if (diff == 0) {
    return (0, saturation, value);
  }

  double hue;
  if (vmax == r) {
    hue = 30.0 * (g - b) / diff;
  } else if (vmax == g) {
    hue = 60.0 + 30.0 * (b - r) / diff;
  } else {
    hue = 120.0 + 30.0 * (r - g) / diff;
  }
  if (hue < 0.0) {
    hue += 180.0;
  }
  final quantizedHue = hue.round() % 180;
  return (quantizedHue, saturation, value);
}
