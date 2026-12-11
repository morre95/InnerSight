/// Instructions shown on screen and spoken by the first-card guide.
enum FirstCardPrompt {
  setup(
    'Sit comfortably facing the camera. Place a few colored UNO number '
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
    'and take a few quiet breaths.',
    touch: 'Double-tap when ready. Hold the screen to repeat an instruction.',
    keyboard: 'Press Space when ready. Press R to repeat an instruction.',
  ),
  draw('Draw one card and hold its face toward the camera.'),
  guess(
    'Take your time. Notice any impression and choose a color and number.',
    touch: 'Double-tap to hear the card.',
    keyboard: 'Press Space to hear the card.',
  ),
  answer(
    'How did your guess go?',
    touch:
        'Swipe up for both right. Swipe left for color only. '
        'Swipe right for number only. Swipe down for a miss.',
    keyboard:
        'Use the arrow keys. Up for both right. Left for color only. '
        'Right for number only. Down for a miss.',
  ),
  confirm(
    'You can change your answer.',
    touch: 'Double-tap to lock it in.',
    keyboard: 'Press Space to lock it in.',
  ),
  finished(
    'Practice complete. You can take off your blindfold. '
    'Choose Practice again or Start game.',
  );

  const FirstCardPrompt(
    this._instruction, {
    this.touch = '',
    this.keyboard = '',
  });
  final String _instruction;
  final String touch;
  final String keyboard;

  String textFor({required bool web}) {
    final controls = web ? keyboard : touch;
    return controls.isEmpty ? _instruction : '$_instruction $controls';
  }
}
