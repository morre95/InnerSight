import 'dart:io';

import 'package:innersight_mobile/src/first_card_prompt.dart';

/// Supplies the same narration to the browser clip exporter as to the app.
void main() {
  for (final prompt in FirstCardPrompt.values) {
    stdout.writeln(prompt.textFor(web: true));
  }
}
