import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_overlay.dart';
import 'cards.dart';
import 'frame_prep.dart';
import 'recognition.dart';

/// Live camera preview that recognizes the cards in view and outlines them.
///
/// Owns the camera. Reports every recognized frame through [onCards], so the
/// screen around it decides what to do with the cards.
class CardCameraView extends StatefulWidget {
  const CardCameraView({
    super.key,
    required this.detector,
    required this.config,
    required this.onCards,
    required this.minConfidence,
    this.onActiveLensChanged,
    this.preferredLensDirection = CameraLensDirection.back,
    this.concealCard = false,
    this.errorPadding = const EdgeInsets.fromLTRB(28, 88, 28, 148),
  });

  /// Finds the cards in every frame. It is not disposed by this view.
  final CardDetector detector;

  /// The ranks and input size of the model behind [detector].
  final ModelConfig config;

  /// Called for every recognized frame with its cards and how long it took.
  final void Function(
    PreparedFrame frame,
    List<RecognizedCard> cards,
    int latencyMs,
  )
  onCards;

  /// Detections below this confidence are ignored.
  final double minConfidence;

  /// Which way the starting camera should face, when available.
  final CameraLensDirection preferredLensDirection;

  /// Reports the lens actually opened, or null when the controller is released.
  final ValueChanged<CameraLensDirection?>? onActiveLensChanged;

  /// Covers the live picture while the camera continues to read cards.
  final bool concealCard;
  final EdgeInsets errorPadding;

  @override
  State<CardCameraView> createState() => CardCameraViewState();
}

class CardCameraViewState extends State<CardCameraView>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = const [];
  int _selectedCameraIndex = 0;
  CameraController? _cameraController;
  Future<void> _cameraQueue = Future<void>.value();

  bool _isInitializing = true;
  bool _isProcessing = false;
  bool _suspendedForBackground = false;
  String? _errorMessage;

  List<RecognizedCard> _cards = const [];
  int _frameWidth = 1;
  int _frameHeight = 1;

  bool get hasSeveralCameras => _cameras.length > 1;

  void _setCameraController(CameraController? controller) {
    if (!mounted) return;
    final oldLens = _cameraController?.description.lensDirection;
    setState(() {
      _cameraController = controller;
      _cards = const [];
      if (controller != null) {
        _frameWidth = 1;
        _frameHeight = 1;
        _isInitializing = false;
        _errorMessage = null;
      }
    });
    final lens = controller?.description.lensDirection;
    if (lens != oldLens) widget.onActiveLensChanged?.call(lens);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bootstrap());
  }

  /// Serializes camera open/switch/dispose calls so CameraX singleton state
  /// can never be mutated concurrently (e.g. during permission dialog resume).
  Future<void> _enqueueCameraOp(Future<void> Function() action) {
    final next = _cameraQueue.then((_) => action()).catchError((
      Object error,
      StackTrace stack,
    ) {
      debugPrint('Camera operation error: $error\n$stack');
    });
    _cameraQueue = next;
    return next;
  }

  List<CameraDescription> _selectPrimaryCameras(
    List<CameraDescription> allCameras,
  ) {
    CameraDescription? primaryBack;
    CameraDescription? primaryFront;
    for (final cam in allCameras) {
      if (cam.lensDirection == CameraLensDirection.back &&
          primaryBack == null) {
        primaryBack = cam;
      } else if (cam.lensDirection == CameraLensDirection.front &&
          primaryFront == null) {
        primaryFront = cam;
      }
    }
    final primary = <CameraDescription>[?primaryBack, ?primaryFront];
    return primary.isNotEmpty ? primary : allCameras;
  }

  String _compactErrorMessage(Object error) {
    if (error is CameraException) {
      if (error.code.contains('AccessDenied') ||
          error.code == 'NotAllowedError') {
        return kIsWeb
            ? 'Allow camera access in your browser settings. Then choose Retry Camera.'
            : 'Allow camera access in your app settings. Then choose Retry Camera.';
      }
      final rawDesc = (error.description ?? '').trim();
      final firstLine = rawDesc.isEmpty
          ? 'Please grant camera permission and try again.'
          : rawDesc.split('\n').first.trim();
      return 'Camera error (${error.code}): $firstLine';
    }
    if (error is PlatformException) {
      final rawMsg = (error.message ?? '').trim();
      final firstLine = rawMsg.isEmpty
          ? error.code
          : rawMsg.split('\n').first.trim();
      return 'Platform error: $firstLine';
    }
    return error.toString().split('\n').first.trim();
  }

  Future<void> _safeDisposeController(CameraController? controller) async {
    if (controller == null) return;
    try {
      if (controller.value.isInitialized &&
          controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
    } catch (error) {
      debugPrint('Ignored stopImageStream error during dispose: $error');
    }
    try {
      await controller.dispose();
    } catch (error) {
      debugPrint('Ignored controller.dispose error: $error');
    }
  }

  Future<void> _bootstrap() {
    return _enqueueCameraOp(() async {
      if (!mounted) return;
      setState(() {
        _isInitializing = true;
        _errorMessage = null;
      });

      try {
        final discovered = await availableCameras();
        if (discovered.isEmpty) {
          if (!mounted) return;
          setState(() {
            _errorMessage = 'No cameras found on this device.';
            _isInitializing = false;
          });
          return;
        }

        _cameras = _selectPrimaryCameras(discovered);
        final preferredIndex = _cameras.indexWhere(
          (camera) => camera.lensDirection == widget.preferredLensDirection,
        );
        _selectedCameraIndex = preferredIndex < 0 ? 0 : preferredIndex;

        await _startCameraInternal(_cameras[_selectedCameraIndex]);
      } catch (error, stack) {
        debugPrint('Bootstrap error: $error\n$stack');
        if (!mounted) return;
        setState(() {
          _errorMessage =
              'Initialization failed: ${_compactErrorMessage(error)}';
          _isInitializing = false;
        });
      }
    });
  }

  Future<void> _startCameraInternal(CameraDescription description) async {
    final previous = _cameraController;
    if (previous != null) {
      _setCameraController(null);
      await _safeDisposeController(previous);
    }

    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );

    try {
      await controller.initialize();
      if (!mounted) {
        await _safeDisposeController(controller);
        return;
      }

      // Mount CameraPreview first so CameraX's Flutter surface producer attaches
      // cleanly before image analysis starts streaming.
      _setCameraController(controller);

      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _cameraController != controller) {
        return;
      }

      await controller.startImageStream(_onCameraFrame);
    } catch (error, stack) {
      debugPrint('Start camera error: $error\n$stack');
      if (_cameraController == controller) {
        _setCameraController(null);
      }
      await _safeDisposeController(controller);
      if (!mounted) return;
      setState(() {
        _errorMessage = _compactErrorMessage(error);
        _isInitializing = false;
      });
    }
  }

  void _onCameraFrame(CameraImage image) {
    final controller = _cameraController;
    if (_isProcessing || controller == null || !mounted) {
      return;
    }

    _isProcessing = true;
    unawaited(_processFrame(image, controller));
  }

  Future<void> _processFrame(
    CameraImage image,
    CameraController controller,
  ) async {
    final stopwatch = Stopwatch()..start();
    try {
      final prepared = await prepareCameraFrame(
        image,
        sensorOrientation: controller.description.sensorOrientation,
        inputSize: widget.config.inputSize,
      );
      final recognized = await recognizeCards(
        prepared,
        widget.detector,
        widget.config,
        minConfidence: widget.minConfidence,
        isFacingPlayer: _isFacingPlayer(controller),
      );
      stopwatch.stop();

      if (!mounted || _cameraController != controller) return;
      setState(() {
        _cards = recognized;
        _frameWidth = prepared.uprightWidth;
        _frameHeight = prepared.uprightHeight;
      });
      widget.onCards(prepared, recognized, stopwatch.elapsedMilliseconds);
    } catch (error) {
      debugPrint('Frame recognition error: $error');
    } finally {
      _isProcessing = false;
    }
  }

  /// Whether the camera looks at the player, as a mirror does. Its preview is
  /// mirrored then, and the left of its frame is the player's right.
  bool _isFacingPlayer(CameraController controller) {
    final lensDirection = controller.description.lensDirection;
    // camera_web also mirrors cameras whose facing direction is unknown.
    return kIsWeb
        ? lensDirection != CameraLensDirection.back
        : lensDirection == CameraLensDirection.front;
  }

  Future<void> switchCamera() {
    if (_cameras.length < 2 || _isInitializing) {
      return Future<void>.value();
    }
    return _enqueueCameraOp(() async {
      if (!mounted || _cameras.length < 2) return;
      setState(() {
        _isInitializing = true;
        _cards = const [];
      });
      _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
      await _startCameraInternal(_cameras[_selectedCameraIndex]);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Only suspend on full background (`paused`), NOT `inactive` (which fires
    // when Android displays the runtime Camera Permission dialog).
    if (state == AppLifecycleState.paused) {
      if (_cameraController != null) {
        _suspendedForBackground = true;
        unawaited(
          _enqueueCameraOp(() async {
            final active = _cameraController;
            _setCameraController(null);
            await _safeDisposeController(active);
          }),
        );
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_suspendedForBackground && _cameras.isNotEmpty) {
        _suspendedForBackground = false;
        unawaited(
          _enqueueCameraOp(() async {
            if (!mounted) return;
            setState(() {
              _isInitializing = true;
            });
            await _startCameraInternal(_cameras[_selectedCameraIndex]);
          }),
        );
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    _cameraController = null;
    unawaited(_safeDisposeController(controller));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return SafeArea(
        child: Padding(
          padding: widget.errorPadding,
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_off_outlined,
                    color: Colors.white70,
                    size: 52,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _bootstrap,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry Camera'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final controller = _cameraController;
    if (_isInitializing ||
        controller == null ||
        !controller.value.isInitialized) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: Colors.white),
            SizedBox(height: 16),
            Text(
              'Starting the camera...',
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    }

    final overlay = widget.concealCard
        ? const ColoredBox(
            color: Colors.black,
            child: Center(
              child: Icon(Icons.hearing, size: 48, color: Colors.white70),
            ),
          )
        : CustomPaint(
            painter: CardOverlayPainter(
              cards: _cards,
              frameWidth: _frameWidth,
              frameHeight: _frameHeight,
              mirrorHorizontal: _isFacingPlayer(controller),
            ),
          );

    if (kIsWeb) {
      // The browser delivers an upright frame. Giving the video its actual
      // aspect ratio prevents its cover style from cropping the image.
      return Center(
        child: AspectRatio(
          aspectRatio: _frameWidth > 1
              ? _frameWidth / _frameHeight
              : controller.value.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [controller.buildPreview(), overlay],
          ),
        ),
      );
    }

    return Center(child: CameraPreview(controller, child: overlay));
  }
}
