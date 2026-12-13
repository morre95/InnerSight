import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import 'cards.dart';
import 'frame_prep.dart';
import 'recognition.dart';

/// Runs the InnerSight single-card network on [PreparedFrame] inputs.
class OnnxCardDetector implements CardDetector {
  OnnxCardDetector._({required OrtSession session, required this.config})
    : _session = session,
      _inputName = session.inputNames.first,
      _outputName = session.outputNames.first;

  static Future<OnnxCardDetector> fromAssets({
    String modelAsset = 'assets/models/card.onnx',
    String configAsset = 'assets/models/model_config.json',
  }) async {
    final configJson = await rootBundle.loadString(configAsset);
    final config = ModelConfig.fromJsonString(configJson);
    final ort = OnnxRuntime();
    final session = kIsWeb
        ? await ort.createSession(
            'assets/$modelAsset',
            options: OrtSessionOptions(providers: [OrtProvider.WEB_ASSEMBLY]),
          )
        : await _createNativeSession(ort, modelAsset);

    return OnnxCardDetector._(session: session, config: config);
  }

  static Future<OrtSession> _createNativeSession(
    OnnxRuntime ort,
    String modelAsset,
  ) async {
    final modelPath = await _materializeModelAsset(modelAsset);
    try {
      return await ort.createSession(
        modelPath,
        options: OrtSessionOptions(
          intraOpNumThreads: 4,
          providers: [OrtProvider.XNNPACK, OrtProvider.CPU],
        ),
      );
    } catch (_) {
      return ort.createSession(
        modelPath,
        options: OrtSessionOptions(intraOpNumThreads: 4),
      );
    }
  }

  /// Writes [modelAsset] to a content-hashed file in [Directory.systemTemp] so
  /// re-exporting new weights with the same asset name never loads a stale cache.
  static Future<String> _materializeModelAsset(String modelAsset) async {
    final byteData = await rootBundle.load(modelAsset);
    final bytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );

    // 32-bit FNV-1a fingerprint sampled across the buffer + exact byte length.
    var hash = 0x811c9dc5;
    final step = math.max(1, bytes.length ~/ 4096);
    for (var i = 0; i < bytes.length; i += step) {
      hash ^= bytes[i];
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final hexHash = hash.toRadixString(16).padLeft(8, '0');
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}'
      'card-${bytes.length}-$hexHash.onnx',
    );
    if (!await file.exists()) {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
    }
    return file.path;
  }

  final OrtSession _session;
  final String _inputName;
  final String _outputName;
  final ModelConfig config;

  @override
  Future<List<Detection>> detect(
    PreparedFrame frame, {
    required double minConfidence,
  }) async {
    final inputValue = await OrtValue.fromList(frame.inputTensor, [
      1,
      3,
      frame.inputSize,
      frame.inputSize,
    ]);
    Map<String, OrtValue>? outputs;
    try {
      outputs = await _session.run({_inputName: inputValue});
      final outputValue = outputs[_outputName] ?? outputs.values.first;
      final flat = (await outputValue.asFlattenedList()).cast<num>();
      return decodeCardOutput(
        rawOutput: flat,
        ranks: config.ranks,
        minConfidence: minConfidence,
        letterboxScale: frame.letterboxScale,
        padLeft: frame.padLeft,
        padTop: frame.padTop,
        imageWidth: frame.uprightWidth,
        imageHeight: frame.uprightHeight,
      );
    } finally {
      await inputValue.dispose();
      if (outputs != null) {
        for (final tensor in outputs.values) {
          await tensor.dispose();
        }
      }
    }
  }

  Future<void> dispose() async {
    await _session.close();
  }
}

/// The network returns one center and size in input pixels followed by one
/// score per rank. Low scores across all ranks mean no card is in view.
List<Detection> decodeCardOutput({
  required List<num> rawOutput,
  required List<String> ranks,
  required double minConfidence,
  required double letterboxScale,
  required int padLeft,
  required int padTop,
  required int imageWidth,
  required int imageHeight,
}) {
  if (rawOutput.length != 4 + ranks.length || ranks.isEmpty) {
    throw const FormatException('Card model output does not match the ranks.');
  }
  if (letterboxScale <= 0 || rawOutput.any((value) => !value.isFinite)) {
    return const [];
  }
  var best = 0;
  for (var i = 1; i < ranks.length; i++) {
    if (rawOutput[4 + i] > rawOutput[4 + best]) best = i;
  }
  final score = rawOutput[4 + best].toDouble();
  if (score < minConfidence) return const [];

  final cx = rawOutput[0] - padLeft;
  final cy = rawOutput[1] - padTop;
  final halfWidth = rawOutput[2] / 2;
  final halfHeight = rawOutput[3] / 2;
  int unpad(num value, int limit) =>
      (value / letterboxScale).round().clamp(0, limit);
  final box = Box(
    x1: unpad(cx - halfWidth, imageWidth),
    y1: unpad(cy - halfHeight, imageHeight),
    x2: unpad(cx + halfWidth, imageWidth),
    y2: unpad(cy + halfHeight, imageHeight),
  );
  if (box.width <= 0 || box.height <= 0) return const [];
  return [Detection(rank: ranks[best], confidence: score, box: box)];
}
