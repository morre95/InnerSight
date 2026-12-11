import 'dart:async';
import 'dart:typed_data';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:innersight_mobile/src/announcer.dart';
import 'package:innersight_mobile/src/card_camera_view.dart';
import 'package:innersight_mobile/src/card_picture.dart';
import 'package:innersight_mobile/src/cards.dart';
import 'package:innersight_mobile/src/example_uploader.dart';
import 'package:innersight_mobile/src/first_card_prompt.dart';
import 'package:innersight_mobile/src/frame_prep.dart';
import 'package:innersight_mobile/src/game_display_preference.dart';
import 'package:innersight_mobile/src/home_screen.dart';
import 'package:innersight_mobile/src/result_board.dart';
import 'package:innersight_mobile/src/game_screen.dart';
import 'package:innersight_mobile/src/recognition.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

const _backCamera = CameraDescription(
  name: 'back',
  lensDirection: CameraLensDirection.back,
  sensorOrientation: 90,
);
const _frontCamera = CameraDescription(
  name: 'front',
  lensDirection: CameraLensDirection.front,
  sensorOrientation: 270,
);

/// Stands in for the cameras of the phone. It keeps track of which cameras
/// are open, and never sends a frame.
class _FakeCameraPlatform extends CameraPlatform {
  _FakeCameraPlatform(this.cameras);

  final List<CameraDescription> cameras;
  bool denyPermission = false;

  /// The name of every camera that is open now, by its id.
  final Map<int, String> openCameras = {};

  /// The name of every camera that was opened, in the order they were.
  final List<String> opened = [];

  /// The most cameras that were open at the same time.
  int mostOpenAtOnce = 0;

  final Map<int, StreamController<CameraInitializedEvent>> _initialized = {};

  @override
  Future<List<CameraDescription>> availableCameras() async => cameras;

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings? mediaSettings,
  ) async {
    if (denyPermission) throw CameraException('CameraAccessDenied', 'Denied');
    final cameraId = opened.length;
    opened.add(cameraDescription.name);
    openCameras[cameraId] = cameraDescription.name;
    if (openCameras.length > mostOpenAtOnce) {
      mostOpenAtOnce = openCameras.length;
    }
    _initialized[cameraId] = StreamController.broadcast();
    return cameraId;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized[cameraId]!.stream;

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    _initialized[cameraId]!.add(
      CameraInitializedEvent(
        cameraId,
        480,
        640,
        ExposureMode.auto,
        false,
        FocusMode.auto,
        false,
      ),
    );
  }

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) => StreamController<CameraImageData>().stream;

  @override
  Widget buildPreview(int cameraId) => const SizedBox.expand();

  @override
  Future<void> dispose(int cameraId) async {
    openCameras.remove(cameraId);
  }
}

const _redSeven = RecognizedCard(
  detection: Detection(
    rank: '7',
    confidence: 0.9,
    box: Box(x1: 0, y1: 0, x2: 1, y2: 1),
  ),
  color: CardColor.red,
);

/// Stands in for the inbox: remembers what was sent.
class _RememberingUploader implements ExampleUploader {
  final List<(RoundFrame, CardFace)> sent = [];

  @override
  Future<void> upload(RoundFrame frame, CardFace trueCard) async {
    sent.add((frame, trueCard));
  }
}

class _NeverCalledDetector implements CardDetector {
  @override
  Future<List<Detection>> detect(
    PreparedFrame frame, {
    required double minConfidence,
  }) async => const [];
}

void main() {
  final cameraView = GlobalKey<CardCameraViewState>();
  final brightnessCalls = <String>[];

  setUp(() {
    brightnessCalls.clear();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Future<_FakeCameraPlatform> openScreen(
    WidgetTester tester,
    Widget screen, {
    List<CameraDescription> cameras = const [_backCamera, _frontCamera],
  }) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('innersight/game_display'),
      (call) async {
        brightnessCalls.add(call.method);
        return null;
      },
    );
    final platform = _FakeCameraPlatform(cameras);
    CameraPlatform.instance = platform;
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.pumpWidget(MaterialApp(home: screen));
    await _letCameraWorkFinish(tester);
    return platform;
  }

  Future<_FakeCameraPlatform> openView(
    WidgetTester tester, {
    List<CameraDescription> cameras = const [_backCamera, _frontCamera],
  }) => openScreen(
    tester,
    CardCameraView(
      key: cameraView,
      detector: _NeverCalledDetector(),
      config: ModelConfig.defaults(),
      minConfidence: 0.5,
      onCards: (frame, cards, latencyMs) {},
    ),
    cameras: cameras,
  );

  Future<_FakeCameraPlatform> openGame(
    WidgetTester tester,
    List<CameraDescription> cameras, {
    int cardCount = 10,
    ExampleUploader? uploader,
  }) {
    final dimming = GameDisplayPreference.dimming();
    addTearDown(dimming.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_tts'),
      (_) async => null,
    );
    return openScreen(
      tester,
      GameScreen(
        cardCount: cardCount,
        detector: _NeverCalledDetector(),
        config: ModelConfig.defaults(),
        minConfidence: 0.5,
        speaksResult: false,
        dimDisplay: dimming,
        uploader: uploader,
      ),
      cameras: cameras,
    );
  }

  /// Delivers enough frames for the reading (or absence) to settle.
  Future<void> showCards(
    WidgetTester tester,
    List<RecognizedCard> cards,
  ) async {
    final view = tester.widget<CardCameraView>(find.byType(CardCameraView));
    final frame = PreparedFrame(
      rgbBytes: Uint8List.fromList([255, 0, 0]),
      uprightWidth: 1,
      uprightHeight: 1,
      inputTensor: Float32List(3),
      inputSize: 1,
      letterboxScale: 1,
      padLeft: 0,
      padTop: 0,
    );
    for (var i = 0; i < stableFrameCount; i++) {
      view.onCards(frame, cards, 0);
    }
    await tester.pump();
  }

  group('GameScreen', () {
    Future<void> openControls(WidgetTester tester) async {
      await tester.longPress(find.byType(CardCameraView));
      await tester.pumpAndSettle();
    }

    testWidgets('dims only while the game is visible and active', (
      tester,
    ) async {
      await openGame(tester, [_frontCamera]);
      expect(brightnessCalls, ['dim']);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(brightnessCalls, ['dim', 'restore']);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(brightnessCalls, ['dim', 'restore', 'dim']);

      brightnessCalls.clear();
      await openControls(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(brightnessCalls, ['restore']);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(brightnessCalls, ['restore', 'dim']);
      await tester.pumpWidget(const SizedBox());
      expect(brightnessCalls, ['restore', 'dim', 'restore']);
    });

    testWidgets('shows the active lens and requires a hold to switch cameras', (
      tester,
    ) async {
      final platform = await openGame(tester, [_backCamera, _frontCamera]);

      expect(platform.opened, ['front']);
      expect(find.byIcon(Icons.hearing), findsOneWidget);
      expect(find.byIcon(Icons.camera_front), findsOneWidget);
      expect(find.text('Front camera'), findsOneWidget);
      expect(find.byIcon(Icons.cameraswitch), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);

      await tester.tap(find.text('Front camera'));
      await tester.pump(kDoubleTapTimeout);
      expect(platform.opened, ['front']);
      expect(find.text('End the session'), findsNothing);
      await openControls(tester);
      await tester.tap(find.text('Switch camera'));
      await _letCameraWorkFinish(tester);

      expect(platform.openCameras.values, ['back']);
      expect(find.byIcon(Icons.camera_rear), findsOneWidget);
      expect(find.text('Back camera'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('End the session'), findsNothing);
    });

    Future<void> openAdvancedSettings(WidgetTester tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (_) async => null,
      );
      await openScreen(
        tester,
        HomeScreen(
          loadCardModel: () async => (
            detector: _NeverCalledDetector(),
            config: ModelConfig.defaults(),
          ),
        ),
      );
      await tester.tap(find.text('Advanced'));
      await tester.pump();
    }

    testWidgets('remembers the dimming choice across games and app restarts', (
      tester,
    ) async {
      final dimming = find.widgetWithText(
        SwitchListTile,
        'Dim screen during games',
      );
      final start = find.text('Start game');

      await openAdvancedSettings(tester);
      expect(tester.widget<SwitchListTile>(dimming).value, isTrue);
      for (final enabled in [false, true]) {
        await tester.ensureVisible(dimming);
        await tester.tap(dimming);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        await openAdvancedSettings(tester);
        expect(tester.widget<SwitchListTile>(dimming).value, enabled);

        brightnessCalls.clear();
        await tester.ensureVisible(start);
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.hearing), findsOneWidget);
        expect(brightnessCalls, enabled ? ['dim'] : isEmpty);
        await openControls(tester);
        expect(brightnessCalls, enabled ? ['dim', 'restore'] : isEmpty);
        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();
        expect(brightnessCalls, enabled ? ['dim', 'restore', 'dim'] : isEmpty);
        await openControls(tester);
        await tester.tap(find.text('End the session'));
        await tester.pumpAndSettle();
      }
    });

    testWidgets('changes dimming from the menu and remembers it in Advanced', (
      tester,
    ) async {
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Dim screen during games',
      );
      await openAdvancedSettings(tester);
      await tester.tap(find.text('Start game'));
      await tester.pumpAndSettle();
      await showCards(tester, [_redSeven]);
      final camera = CameraPlatform.instance as _FakeCameraPlatform;

      for (final enabled in [false, true, false]) {
        await openControls(tester);
        brightnessCalls.clear();
        expect(tester.widget<SwitchListTile>(toggle).value, !enabled);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(tester.widget<SwitchListTile>(toggle).value, enabled);
        expect(brightnessCalls, isEmpty);

        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();
        expect(brightnessCalls, enabled ? ['dim'] : isEmpty);
        expect(find.text('Card ready'), findsOneWidget);
        expect(camera.opened, ['front']);
      }

      await openControls(tester);
      await tester.tap(find.text('End the session'));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      await tester.pumpWidget(const SizedBox());
      await openAdvancedSettings(tester);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    });

    testWidgets('remembers the camera preview choice and applies it to games', (
      tester,
    ) async {
      await openAdvancedSettings(tester);
      final toggle = find.widgetWithText(
        SwitchListTile,
        'Hide camera preview during games',
      );
      expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
      expect(
        tester.getTopLeft(toggle).dy,
        greaterThan(tester.getTopLeft(find.byType(Slider).last).dy),
      );
      expect(
        tester.getTopLeft(toggle).dy,
        lessThan(
          tester
              .getTopLeft(find.text('Say the result when a game is finished'))
              .dy,
        ),
      );
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await openAdvancedSettings(tester);
      expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
      final start = find.text('Start game');
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      await _letCameraWorkFinish(tester);
      expect(find.byIcon(Icons.hearing), findsNothing);
      expect(find.text('Front camera'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
      expect(
        tester.widget<CardCameraView>(find.byType(CardCameraView)).concealCard,
        isFalse,
      );
      await showCards(tester, [_redSeven]);
      expect(find.text('Card ready'), findsOneWidget);
    });

    testWidgets('starts on the back camera when there is no front camera', (
      tester,
    ) async {
      final platform = await openGame(tester, [_backCamera]);

      expect(platform.openCameras.values, ['back']);
      expect(find.text('Back camera'), findsOneWidget);
      await openControls(tester);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Switch camera'))
            .enabled,
        isFalse,
      );
    });

    testWidgets(
      'keeps the current round on dismiss and shows results when ended deliberately',
      (tester) async {
        await openGame(tester, [_frontCamera]);
        await showCards(tester, [_redSeven]);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await openControls(tester);
        await tester.tap(find.text('Keep playing'));
        await tester.pumpAndSettle();
        expect(find.text('Answer: color right'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(find.text('Card 2 of 10'), findsOneWidget);
        brightnessCalls.clear();
        await openControls(tester);
        await tester.tap(find.text('End the session'));
        await tester.pumpAndSettle();
        expect(find.byType(ResultBoard), findsOneWidget);
        expect(find.text('red 7'), findsOneWidget);
        expect(brightnessCalls, ['restore']);
      },
    );

    testWidgets(
      'clears the lens indicator when the camera closes and restores it on resume',
      (tester) async {
        await openGame(tester, [_frontCamera]);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await _letCameraWorkFinish(tester);
        // Flutter paints again when inactive, before the camera reopens on resume.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        expect(find.text('Front camera'), findsNothing);
        expect(find.text('Camera inactive'), findsOneWidget);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _letCameraWorkFinish(tester);
        expect(find.text('Front camera'), findsOneWidget);
      },
    );

    testWidgets('does not show which card is held up before Space has it '
        'read aloud', (tester) async {
      await openGame(tester, [_frontCamera]);
      await showCards(tester, [_redSeven]);

      expect(find.text('Card ready'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();

      expect(find.textContaining('red 7'), findsOneWidget);
    });

    testWidgets('arrow keys answer and Space locks in the round', (
      tester,
    ) async {
      await openGame(tester, [_frontCamera]);
      await showCards(tester, [_redSeven]);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);

      const answers = [
        (LogicalKeyboardKey.arrowUp, 'both right'),
        (LogicalKeyboardKey.arrowLeft, 'color right'),
        (LogicalKeyboardKey.arrowRight, 'rank right'),
        (LogicalKeyboardKey.arrowDown, 'miss'),
      ];
      for (final (key, answer) in answers) {
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(find.text('Answer: $answer'), findsOneWidget);
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();

      expect(find.text('Card 2 of 10'), findsOneWidget);
      expect(find.text('Answer: -'), findsOneWidget);
    });

    testWidgets('sends the whole frame of a round when collecting', (
      tester,
    ) async {
      final uploader = _RememberingUploader();
      await openGame(tester, [_frontCamera], cardCount: 1, uploader: uploader);
      await showCards(tester, [_redSeven]);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();

      await tester.tap(find.text('red 7'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();

      final (frame, trueCard) = uploader.sent.single;
      expect(frame.rgbBytes, [255, 0, 0]);
      expect(frame.card, _redSeven);
      expect(trueCard, _redSeven.face);
    });

    testWidgets('offers to send no round when not collecting', (tester) async {
      await openGame(tester, [_frontCamera], cardCount: 1);
      await showCards(tester, [_redSeven]);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();

      expect(find.text('red 7'), findsOneWidget);
      expect(find.byTooltip('Send as a training example'), findsNothing);
      expect(brightnessCalls, ['dim', 'restore']);
    });
  });

  group('Guided first card', () {
    test('each instruction describes only the controls of its platform', () {
      for (final prompt in FirstCardPrompt.values) {
        expect(
          prompt.textFor(web: false),
          isNot(
            matches(
              RegExp(r'press |arrow keys|keyboard', caseSensitive: false),
            ),
          ),
        );
        expect(
          prompt.textFor(web: true),
          isNot(
            matches(RegExp(r'tap|swipe|hold the screen', caseSensitive: false)),
          ),
        );
      }
      expect(
        FirstCardPrompt.shuffle.textFor(web: false),
        contains('Hold the screen'),
      );
      expect(FirstCardPrompt.shuffle.textFor(web: true), contains('Press R'));
    });

    Future<_FakeCameraPlatform> openGuide(
      WidgetTester tester,
      List<String> spoken,
    ) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_tts'),
        (call) async {
          if (call.method == 'speak') {
            final args = call.arguments;
            spoken.add(args is Map ? args['text'] as String : args as String);
          }
          return null;
        },
      );
      final platform = await openScreen(
        tester,
        HomeScreen(
          loadCardModel: () async => (
            detector: _NeverCalledDetector(),
            config: ModelConfig.defaults(),
          ),
        ),
      );
      tester.widget<Slider>(find.byType(Slider)).onChanged!(3);
      await tester.pump();
      await tester.tap(find.text('Guide me through my first card'));
      await tester.pumpAndSettle();
      expect(platform.openCameras, isEmpty);
      expect(spoken.last, FirstCardPrompt.setup.textFor(web: false));
      return platform;
    }

    Future<void> warmUp(WidgetTester tester) async {
      await tester.tap(find.text('Open camera'));
      await _letCameraWorkFinish(tester);
      await showCards(tester, [_redSeven]);
      expect(find.textContaining('red seven. Take that card'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(find.text('Try a known card'), findsOneWidget);
      await showCards(tester, []);
      expect(find.text('Shuffle your cards'), findsOneWidget);
    }

    testWidgets(
      'speaks each step, accepts a changed answer then starts a fresh game',
      (tester) async {
        final spoken = <String>[];
        final platform = await openGuide(tester, spoken);
        await warmUp(tester);
        await tester.tap(find.text('I’m ready'));
        await tester.pump(kDoubleTapTimeout);
        expect(spoken.last, FirstCardPrompt.draw.textFor(web: false));
        await showCards(tester, [_redSeven]);
        expect(
          spoken.last,
          'Card ready. ${FirstCardPrompt.guess.textFor(web: false)}',
        );
        expect(
          tester
              .widget<CardCameraView>(find.byType(CardCameraView))
              .concealCard,
          isTrue,
        );
        final count = spoken.length;
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pump();
        expect(spoken.length, count + 1);
        expect(spoken.last, spoken[count - 1]);

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pump();
        expect(
          spoken.last,
          'red seven. ${FirstCardPrompt.answer.textFor(web: false)}',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(
          spoken.last,
          'miss. ${FirstCardPrompt.confirm.textFor(web: false)}',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        expect(
          spoken.last,
          'color right. ${FirstCardPrompt.confirm.textFor(web: false)}',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await _letCameraWorkFinish(tester);

        expect(spoken.last, FirstCardPrompt.finished.textFor(web: false));
        expect(platform.openCameras, isEmpty);
        expect(find.byType(ResultBoard), findsNothing);
        await tester.tap(find.text('Start game'));
        await tester.pumpAndSettle();
        await _letCameraWorkFinish(tester);
        expect(find.text('Card 1 of 3'), findsOneWidget);
        expect(find.byIcon(Icons.hearing), findsOneWidget);
      },
    );

    testWidgets('can repeat, reveal, answer, lock in and replay using touch', (
      tester,
    ) async {
      final spoken = <String>[];
      await openGuide(tester, spoken);
      await warmUp(tester);
      final surface = find.byType(CardCameraView);
      final point = tester.getCenter(surface);
      Future<void> doubleTap() async {
        await tester.tapAt(point);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(point);
        await tester.pump(kDoubleTapTimeout);
      }

      await doubleTap();
      await showCards(tester, [_redSeven]);
      final count = spoken.length;
      await tester.longPressAt(point);
      await tester.pump();
      expect(spoken.length, count + 1);
      expect(spoken.last, spoken[count - 1]);
      await doubleTap();
      await tester.dragFrom(point, const Offset(0, -90));
      await tester.pump();
      expect(
        spoken.last,
        'both right. ${FirstCardPrompt.confirm.textFor(web: false)}',
      );
      await doubleTap();
      await tester.tap(find.text('Practice again'));
      await _letCameraWorkFinish(tester);
      expect(find.text('Try a known card'), findsOneWidget);
      expect(spoken.last, FirstCardPrompt.warmup.textFor(web: false));
    });

    testWidgets('recovers in the guide after camera access was denied', (
      tester,
    ) async {
      final platform = await openGuide(tester, []);
      platform.denyPermission = true;
      await tester.tap(find.text('Open camera'));
      await _letCameraWorkFinish(tester);
      expect(
        find.textContaining('Allow camera access in your app settings'),
        findsOneWidget,
      );
      platform.denyPermission = false;
      await tester.tap(find.text('Retry Camera'));
      await tester.pump(kDoubleTapTimeout);
      await _letCameraWorkFinish(tester);
      expect(platform.openCameras.values, ['front']);
      await showCards(tester, [_redSeven]);
      expect(find.textContaining('red seven. Take that card'), findsOneWidget);
    });
  });

  group('CardCameraView', () {
    testWidgets('opens the back camera first', (tester) async {
      final platform = await openView(tester);

      expect(platform.openCameras.values, ['back']);
    });

    testWidgets('keeps the camera open while the app is inactive', (
      tester,
    ) async {
      final platform = await openView(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await _letCameraWorkFinish(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _letCameraWorkFinish(tester);

      expect(platform.opened, ['back']);
      expect(platform.openCameras.values, ['back']);
    });

    testWidgets('closes the camera when the app is paused', (tester) async {
      final platform = await openView(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _letCameraWorkFinish(tester);

      expect(platform.openCameras, isEmpty);
    });

    testWidgets('opens the same camera again when the app is resumed', (
      tester,
    ) async {
      final platform = await openView(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await _letCameraWorkFinish(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _letCameraWorkFinish(tester);

      expect(platform.opened, ['back', 'back']);
      expect(platform.openCameras.values, ['back']);
    });

    testWidgets('switches to the other camera', (tester) async {
      final platform = await openView(tester);

      unawaited(cameraView.currentState!.switchCamera());
      await _letCameraWorkFinish(tester);

      expect(platform.openCameras.values, ['front']);
    });

    testWidgets('never has two cameras open when it is paused, resumed and '
        'switched at once', (tester) async {
      final platform = await openView(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      unawaited(cameraView.currentState!.switchCamera());
      await _letCameraWorkFinish(tester);

      expect(platform.mostOpenAtOnce, 1);
      expect(platform.openCameras.values, ['front']);
    });

    testWidgets('offers to try again when the phone has no camera', (
      tester,
    ) async {
      await openView(tester, cameras: const []);

      expect(find.text('No cameras found on this device.'), findsOneWidget);
      expect(find.text('Retry Camera'), findsOneWidget);
    });
  });
}

/// Camera calls are queued and wait for a frame to be drawn in between, so a
/// few frames pass before they have all finished. Closing a camera also waits
/// for the real event loop, which the fake clock of a widget test never runs.
Future<void> _letCameraWorkFinish(WidgetTester tester) async {
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  }
}
