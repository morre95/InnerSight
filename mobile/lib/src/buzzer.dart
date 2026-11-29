import 'package:flutter/services.dart';

import 'guessing.dart';

/// The pause between the two buzzes for the back of a card.
const Duration buzzPause = Duration(milliseconds: 250);

/// Makes the phone buzz for the side of a card that settled in view: once for
/// the front, twice for the back.
///
/// It lets a blindfolded player feel which side they hold up, also when the
/// voice cannot be heard.
Future<void> buzzFor(CardSide side) async {
  await HapticFeedback.vibrate();
  if (side == CardSide.back) {
    await Future<void>.delayed(buzzPause);
    await HapticFeedback.vibrate();
  }
}
