import 'cards.dart';
import 'color_classifier.dart';
import 'frame_prep.dart';

/// A card whose box is as tall or as wide as this share of the frame does not
/// fit in the view.
const double fullViewFraction = 0.98;

/// A box that comes this near an edge of the frame, as a share of the frame,
/// is taken for a card that goes on outside the view.
const double edgeFraction = 0.01;

/// Interface for a UNO card rank detector.
abstract interface class CardDetector {
  /// Finds the cards in [frame]. Detections below [minConfidence] are left
  /// out.
  Future<List<Detection>> detect(
    PreparedFrame frame, {
    required double minConfidence,
  });
}

/// The detector that finds the cards, and the ranks and wording of its model.
typedef CardModel = ({CardDetector detector, ModelConfig config});

/// Detects every card in [frame] and classifies its color.
///
/// Mirrors `recognize_cards` in `src/innersight/recognition.py`. The move a
/// card cut off at an edge needs is in the player's own left and right, so
/// it depends on whether the camera [isFacingPlayer]; a desktop webcam
/// always is.
Future<List<RecognizedCard>> recognizeCards(
  PreparedFrame frame,
  CardDetector detector,
  ModelConfig config, {
  required double minConfidence,
  required bool isFacingPlayer,
}) async {
  final detections = await detector.detect(frame, minConfidence: minConfidence);
  return [
    for (final detection in detections)
      _recognize(frame, detection, config, isFacingPlayer: isFacingPlayer),
  ];
}

RecognizedCard _recognize(
  PreparedFrame frame,
  Detection detection,
  ModelConfig config, {
  required bool isFacingPlayer,
}) {
  final isTooClose = _fillsTheView(detection.box, frame);
  return RecognizedCard(
    detection: detection,
    color: readCardColor(frame, detection, config),
    isTooClose: isTooClose,
    // A card too close is cut off as well, but no move to a side helps it.
    neededMove: isTooClose
        ? null
        : _moveIntoView(detection.box, frame, isFacingPlayer: isFacingPlayer),
  );
}

bool _fillsTheView(Box box, PreparedFrame frame) {
  return box.height >= fullViewFraction * frame.uprightHeight ||
      box.width >= fullViewFraction * frame.uprightWidth;
}

/// The move that brings a card cut off at an edge of the frame back into
/// view, or null for a card that is wholly in view.
///
/// The frame is not mirrored. So with the camera facing the player, the left
/// of the frame is the player's right. A card cut off at a corner gets the
/// move to the side first; the other follows once that edge is clear.
CardMove? _moveIntoView(
  Box box,
  PreparedFrame frame, {
  required bool isFacingPlayer,
}) {
  final marginX = edgeFraction * frame.uprightWidth;
  final marginY = edgeFraction * frame.uprightHeight;
  final isCutOffLeft = box.x1 <= marginX;
  final isCutOffRight = box.x2 >= frame.uprightWidth - marginX;
  if (isCutOffLeft != isCutOffRight) {
    return isCutOffLeft == isFacingPlayer ? CardMove.left : CardMove.right;
  }
  final isCutOffAtTop = box.y1 <= marginY;
  final isCutOffAtBottom = box.y2 >= frame.uprightHeight - marginY;
  if (isCutOffAtTop != isCutOffAtBottom) {
    return isCutOffAtTop ? CardMove.down : CardMove.up;
  }
  return null;
}

/// Determines the [CardColor] for a single [detection]. Only a number or
/// action card has a color to read from the picture.
CardColor readCardColor(
  PreparedFrame frame,
  Detection detection,
  ModelConfig config,
) {
  return config.fixedColor(detection.rank) ??
      classifyCardColor(
        rgbBytes: frame.rgbBytes,
        imageWidth: frame.uprightWidth,
        imageHeight: frame.uprightHeight,
        box: detection.box,
      );
}
