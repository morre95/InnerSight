import 'cards.dart';

/// Number of consecutive frames a card must stay in view, or absent, to settle.
const int stableFrameCount = 5;

const String tooClosePhrase = 'Too close';

/// Converts a [CardFace] into its spoken English phrase (e.g. "red seven", "card back").
String spokenName(
  CardFace face, {
  Map<String, String> spokenRanks = defaultSpokenRanks,
}) {
  return face.describe(spokenRanks[face.rank] ?? face.rank);
}

/// Follows a value that is read anew in every frame, and tells when it has
/// settled: when it has been the same for [stableFrameCount] frames in a row.
///
/// Direct port of `SettlingValue` in `src/innersight/announcement.py`.
class SettlingValue<Value> {
  SettlingValue(Value initial) : _candidate = initial, _settled = initial;

  Value _candidate;
  int _candidateFrameCount = 0;
  Value _settled;

  /// The value that last settled.
  Value get settled => _settled;

  /// Takes in the value of one frame; tells whether it settles on something
  /// new in it.
  bool observe(Value value) {
    if (value == _candidate) {
      _candidateFrameCount += 1;
    } else {
      _candidate = value;
      _candidateFrameCount = 1;
    }

    final isSettled = _candidateFrameCount == stableFrameCount;
    if (!isSettled || value == _settled) {
      return false;
    }
    _settled = value;
    return true;
  }
}

RecognizedCard? _surest(Iterable<RecognizedCard> cards) {
  RecognizedCard? best;
  for (final card in cards) {
    if (best == null || card.detection.confidence > best.detection.confidence) {
      best = card;
    }
  }
  return best;
}

/// What a [CardWatcher] makes of one frame: the card that settled in view in
/// this frame, or null in every other frame, whether a card has settled too
/// close to the camera in this frame, and the move a card has settled in
/// need of in this frame, or null in every other frame.
typedef CardSighting = ({
  RecognizedCard? settledCard,
  bool isTooCloseWarningDue,
  CardMove? moveDue,
});

/// What to tell the player about how the card is held, or null in a frame
/// with nothing to tell. A card too close has no needed move, so the two
/// never come in the same frame.
String? holdingWarning(CardSighting sighting) {
  return sighting.isTooCloseWarningDue
      ? tooClosePhrase
      : sighting.moveDue?.phrase;
}

/// Follows the card held up to the camera from frame to frame.
///
/// It reports a card once when it settles in view, and again only after a
/// change. It tells once when a card is held too close to the camera, and
/// again only after it was not. The same goes for the move a card cut off
/// at an edge of the view needs, but only while the card cannot be told.
///
/// Port of `CardWatcher` in `src/innersight/announcement.py`, which does not
/// have the needed move yet.
class CardWatcher {
  final SettlingValue<CardFace?> _face = SettlingValue(null);
  final SettlingValue<bool> _isTooClose = SettlingValue(false);
  final SettlingValue<CardMove?> _neededMove = SettlingValue(null);

  /// The face that last settled in view, or null when no card is in view.
  CardFace? get settled => _face.settled;

  /// Takes in the cards of one frame. With several, the surest one counts.
  CardSighting observe(List<RecognizedCard> cards) {
    final settledCard = _settleCard(cards);
    return (
      settledCard: settledCard,
      isTooCloseWarningDue: _settleTooClose(cards),
      moveDue: _settleNeededMove(cards),
    );
  }

  /// Returns the card on the frame it settles in view, and null otherwise.
  ///
  /// A card whose color could not be read is not a card that exists, such as
  /// "unknown 5". A frame that shows only such cards is left out, so the card
  /// is read again in the next frame, and neither settles under a wrong name
  /// nor counts as taken away.
  RecognizedCard? _settleCard(List<RecognizedCard> cards) {
    final card = _surest(
      cards.where((card) => card.color != CardColor.unknown),
    );
    if (cards.isNotEmpty && card == null) {
      return null;
    }
    return _face.observe(card?.face) ? card : null;
  }

  /// Returns true on the frame the card has settled too close.
  ///
  /// A card too close is often one whose color cannot be read, and it needs
  /// the warning all the same. So here the surest of all the cards counts,
  /// readable or not.
  bool _settleTooClose(List<RecognizedCard> cards) {
    final isTooClose = _surest(cards)?.isTooClose ?? false;
    return _isTooClose.observe(isTooClose) && isTooClose;
  }

  /// Returns the move on the frame a card has settled in need of it.
  ///
  /// The move is there to get a card read. So a card that is told all the
  /// same needs none, however it is held. One whose color cannot be read, or
  /// whose reading changes from frame to frame, does; so as with a card too
  /// close, the surest of all the cards counts, readable or not.
  ///
  /// Must be called after [_settleCard] has taken in the same frame.
  CardMove? _settleNeededMove(List<RecognizedCard> cards) {
    final neededMove = _isTold(cards) ? null : _surest(cards)?.neededMove;
    return _neededMove.observe(neededMove) ? neededMove : null;
  }

  /// Whether the frame shows the card that has settled in view.
  bool _isTold(List<RecognizedCard> cards) {
    final card = _surest(
      cards.where((card) => card.color != CardColor.unknown),
    );
    return card != null && card.face == _face.settled;
  }
}

/// Adds a [warning] about how the card is held to what is said, if anything.
///
/// A new phrase cuts off the one being spoken. So when the warning comes while
/// the name of the card is spoken, it has to say the name again, or the player
/// never hears it.
String withWarning(String? phrase, String warning) {
  return phrase == null ? warning : '$phrase. $warning';
}

/// Announces a card once when it settles in view, and again only after a
/// change. Also says when the card is held too close to the camera, and
/// which way to move a card cut off at an edge of the view that it cannot
/// tell.
///
/// Port of `CardAnnouncer` in `src/innersight/announcement.py`, which does
/// not have the needed move yet.
class CardAnnouncer {
  CardAnnouncer({required this.say, this.spokenRanks = defaultSpokenRanks});

  final void Function(String phrase) say;
  final Map<String, String> spokenRanks;
  final CardWatcher _watcher = CardWatcher();

  CardFace? get announced => _watcher.settled;

  void observe(List<RecognizedCard> cards) {
    final sighting = _watcher.observe(cards);
    final card = sighting.settledCard;
    final warning = holdingWarning(sighting);
    if (warning != null) {
      final face = _watcher.settled;
      say(
        withWarning(
          face == null ? null : spokenName(face, spokenRanks: spokenRanks),
          warning,
        ),
      );
    } else if (card != null) {
      say(spokenName(card.face, spokenRanks: spokenRanks));
    }
  }
}
