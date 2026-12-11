/// Instructions shown on screen and spoken by the first-card guide.
enum FirstCardPrompt {
  setup(
    'Sit comfortably and prop up your device. Place a few colored UNO number '
    'cards within reach. When you can hear this voice choose Open camera. '
    'Allow camera access before putting on a blindfold.',
  ),
  warmup(
    'Hold a known number card with its face toward the camera. '
    'Keep it still until you hear its name.',
  ),
  remove('Take that card out of view.'),
  shuffle(
    'Shuffle the cards face down. Put on your blindfold if you use one '
    'and take a few quiet breaths. Double-tap or press Space when ready. '
    'Hold the screen or press R to repeat a practice instruction.',
  ),
  draw('Draw one card and hold its face toward the camera.'),
  guess(
    'Take your time. Notice any impression and choose a color and number. '
    'Double-tap or press Space to hear the card.',
  ),
  answer(
    'How did your guess go? Swipe or use the arrow keys. Up for both right. '
    'Left for color only. Right for number only. Down for a miss.',
  ),
  confirm(
    'You can change your answer. Double-tap or press Space to lock it in.',
  ),
  finished(
    'Practice complete. You can take off your blindfold. '
    'Choose Practice again or Start game.',
  );

  const FirstCardPrompt(this.text);
  final String text;
}
