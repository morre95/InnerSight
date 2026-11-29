import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:innersight_mobile/src/buzzer.dart';
import 'package:innersight_mobile/src/guessing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// How many times the phone was made to buzz.
  late int buzzCount;

  setUp(() {
    buzzCount = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            buzzCount += 1;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('buzzFor', () {
    testWidgets('buzzes once for the front of a card', (tester) async {
      final buzzing = buzzFor(CardSide.front);
      await tester.pump(buzzPause);
      await buzzing;

      expect(buzzCount, 1);
    });

    testWidgets('buzzes twice for the back of a card', (tester) async {
      final buzzing = buzzFor(CardSide.back);
      await tester.pump(buzzPause);
      await buzzing;

      expect(buzzCount, 2);
    });
  });
}
