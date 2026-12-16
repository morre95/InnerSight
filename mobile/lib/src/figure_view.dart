import 'dart:math';

import 'package:flutter/material.dart';

import 'color_game.dart';

/// How much of the shorter side of its room a shape takes up.
const double shapeSizeFactor = 0.6;

/// The color a figure fills its room with.
Color screenColorFor(FigureColor color) {
  return switch (color) {
    FigureColor.blue => const Color(0xFF0050FF),
    FigureColor.red => const Color(0xFFFF0000),
    FigureColor.yellow => const Color(0xFFFFEB00),
    FigureColor.green => const Color(0xFF00A651),
    FigureColor.orange => const Color(0xFFFF8000),
    FigureColor.pink => const Color(0xFFFF69B4),
    FigureColor.gray => const Color(0xFF808080),
    FigureColor.white => const Color(0xFFFFFFFF),
    FigureColor.black => const Color(0xFF000000),
  };
}

/// The color a shape is drawn in, to stand out from the color around it:
/// black on a light color and white on a dark one.
Color shapeColorOn(Color screenColor) {
  return ThemeData.estimateBrightnessForColor(screenColor) == Brightness.dark
      ? Colors.white
      : Colors.black;
}

/// Shows a figure: its color fills all the room there is, and its shape, if
/// it has one, is drawn in the middle.
class FigureView extends StatelessWidget {
  const FigureView({super.key, required this.figure});

  final Figure figure;

  @override
  Widget build(BuildContext context) {
    final color = screenColorFor(figure.color);
    final shape = figure.shape;
    return ColoredBox(
      color: color,
      child: SizedBox.expand(
        child: shape == null
            ? null
            : FractionallySizedBox(
                widthFactor: shapeSizeFactor,
                heightFactor: shapeSizeFactor,
                child: CustomPaint(
                  painter: ShapePainter(
                    shape: shape,
                    color: shapeColorOn(color),
                  ),
                ),
              ),
      ),
    );
  }
}

/// Paints one shape in [color], as large as fits in the middle of its room.
class ShapePainter extends CustomPainter {
  const ShapePainter({required this.shape, required this.color});

  final FigureShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // The shape is drawn in a square with sides of length 1.
    final side = size.shortestSide;
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side);
    final fill = Paint()..color = color;
    switch (shape) {
      case FigureShape.circle:
        canvas.drawOval(const Rect.fromLTWH(0, 0, 1, 1), fill);
      case FigureShape.square:
        canvas.drawRect(const Rect.fromLTWH(0.07, 0.07, 0.86, 0.86), fill);
      case FigureShape.triangle:
        canvas.drawPath(_trianglePath(), fill);
      case FigureShape.star:
        canvas.drawPath(_starPath(), fill);
      case FigureShape.cross:
        canvas.drawRect(const Rect.fromLTWH(0.36, 0, 0.28, 1), fill);
        canvas.drawRect(const Rect.fromLTWH(0, 0.36, 1, 0.28), fill);
      case FigureShape.heart:
        canvas.drawPath(_heartPath(), fill);
      case FigureShape.waves:
        final stroke = Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        for (final middle in const [0.2, 0.5, 0.8]) {
          canvas.drawPath(_wavePath(middle), stroke);
        }
    }
  }

  /// A triangle with three equal sides, pointing up.
  static Path _trianglePath() {
    return Path()
      ..moveTo(0.5, 0.07)
      ..lineTo(1, 0.93)
      ..lineTo(0, 0.93)
      ..close();
  }

  /// A star with five points, the first one pointing up.
  static Path _starPath() {
    const center = Offset(0.5, 0.55);
    const outerRadius = 0.5257;
    const innerRadius = outerRadius * 0.382;
    final path = Path();
    for (var corner = 0; corner < 10; corner++) {
      final radius = corner.isEven ? outerRadius : innerRadius;
      final angle = -pi / 2 + corner * pi / 5;
      final point = center + Offset(cos(angle), sin(angle)) * radius;
      if (corner == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  /// A heart, drawn from its tip up the left side and down the right.
  static Path _heartPath() {
    return Path()
      ..moveTo(0.5, 0.94)
      ..cubicTo(0.15, 0.7, 0, 0.47, 0, 0.29)
      ..cubicTo(0, 0.13, 0.12, 0.05, 0.26, 0.05)
      ..cubicTo(0.38, 0.05, 0.46, 0.13, 0.5, 0.24)
      ..cubicTo(0.54, 0.13, 0.62, 0.05, 0.74, 0.05)
      ..cubicTo(0.88, 0.05, 1, 0.13, 1, 0.29)
      ..cubicTo(1, 0.47, 0.85, 0.7, 0.5, 0.94)
      ..close();
  }

  /// One wavy line from side to side, two waves long, around the height
  /// [middle].
  static Path _wavePath(double middle) {
    const left = 0.05;
    const length = 0.9;
    const height = 0.085;
    const stepCount = 48;
    final path = Path()..moveTo(left, middle);
    for (var step = 1; step <= stepCount; step++) {
      final along = step / stepCount;
      path.lineTo(left + along * length, middle - height * sin(along * 4 * pi));
    }
    return path;
  }

  @override
  bool shouldRepaint(ShapePainter oldDelegate) {
    return oldDelegate.shape != shape || oldDelegate.color != color;
  }
}
