import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/link.dart';

import 'camera_screen.dart';
import 'collect_settings.dart';
import 'collect_settings_fields.dart';
import 'detector.dart';
import 'dim_game_display.dart';
import 'example_uploader.dart';
import 'first_card_guide.dart';
import 'game_display_preference.dart';
import 'game_screen.dart';
import 'recognition.dart';
import 'tts_speaker.dart';

export 'recognition.dart' show CardModel;

const int defaultCardCount = 10;
const int maxCardCount = 50;

const double defaultMinConfidence = 0.50;
const double lowestMinConfidence = 0.20;
const double highestMinConfidence = 0.90;

/// Loads the model that is packed with the app.
Future<CardModel> loadPackedCardModel() async {
  final detector = await OnnxCardDetector.fromAssets();
  return (detector: detector, config: detector.config);
}

/// Where a session is set up: choose how many cards to guess, then start.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.loadCardModel = loadPackedCardModel,
    this.openCollectSettingsStore = PreferencesCollectSettingsStore.new,
  });

  /// Loads the model once, when the app starts.
  final Future<CardModel> Function() loadCardModel;

  /// Opens what keeps the collect settings until the app is started again.
  final CollectSettingsStore Function() openCollectSettingsStore;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _hideGamePreview = GameDisplayPreference.hidePreview();
  final _dimDisplay = GameDisplayPreference.dimming();
  int _cardCount = defaultCardCount;

  double _minConfidence = defaultMinConfidence;
  bool _speaksResult = false;
  bool _showsAdvanced = false;

  late final CollectSettingsStore _collectSettingsStore = widget
      .openCollectSettingsStore();

  /// Null until the settings are read from where they are kept.
  CollectSettings? _collectSettings;

  /// Loaded once and kept for as long as the app runs, as loading is slow.
  final _model = ValueNotifier<AsyncSnapshot<CardModel>>(
    const AsyncSnapshot.waiting(),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_loadCardModel());
    unawaited(_loadCollectSettings());
  }

  Future<void> _loadCollectSettings() async {
    CollectSettings settings;
    try {
      settings = await _collectSettingsStore.load();
    } catch (error, stack) {
      // Without the saved settings, collecting starts turned off.
      debugPrint('Collect settings load error: $error\n$stack');
      settings = const CollectSettings();
    }
    if (!mounted) return;
    setState(() {
      _collectSettings = settings;
    });
  }

  Future<void> _changeCollectSettings(CollectSettings settings) async {
    setState(() {
      _collectSettings = settings;
    });
    try {
      await _collectSettingsStore.save(settings);
    } catch (error, stack) {
      debugPrint('Collect settings save error: $error\n$stack');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The collect settings could not be saved.'),
        ),
      );
    }
  }

  /// Where the frames of misread cards are sent, or null when they are not
  /// collected.
  ExampleUploader? _createUploader() {
    final settings = _collectSettings;
    if (settings == null || !settings.isReady) return null;
    return HttpExampleUploader(
      server: settings.serverUri!,
      token: settings.token.trim(),
    );
  }

  Future<void> _loadCardModel() async {
    _model.value = const AsyncSnapshot.waiting();
    try {
      final cardModel = await widget.loadCardModel();
      await _hideGamePreview.load();
      if (DimGameDisplay.isSupported) await _dimDisplay.load();
      if (mounted) {
        _model.value = AsyncSnapshot.withData(ConnectionState.done, cardModel);
      }
    } catch (error, stack) {
      debugPrint('Card model load error: $error\n$stack');
      if (mounted) {
        _model.value = AsyncSnapshot.withError(ConnectionState.done, error);
      }
    }
  }

  @override
  void dispose() {
    _hideGamePreview.dispose();
    _dimDisplay.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _openGuide() async {
    TtsSpeaker.enableBrowserAudio();
    final route = MaterialPageRoute<bool>(
      builder: (_) => ValueListenableBuilder(
        valueListenable: _model,
        builder: (_, model, _) => FirstCardGuide(
          model: model,
          retryModel: _loadCardModel,
          minConfidence: _minConfidence,
        ),
      ),
    );
    final startGame = await Navigator.of(context).push(route);
    // Let the guide release its camera and voice before starting the game.
    await route.completed;
    if (mounted && startGame == true) _startGame(_model.value.requireData);
  }

  void _startGame(CardModel model) => _open(
    GameScreen(
      cardCount: _cardCount,
      detector: model.detector,
      config: model.config,
      minConfidence: _minConfidence,
      speaksResult: _speaksResult,
      hideCameraPreview: _hideGamePreview.enabled,
      dimDisplay: _dimDisplay,
      uploader: _createUploader(),
    ),
  );

  void _open(Widget screen) {
    TtsSpeaker.enableBrowserAudio();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _showSourceAndLicenses() {
    showAboutDialog(
      context: context,
      applicationName: 'InnerSight',
      applicationLegalese: 'Copyright © 2026 Erik Morén',
      children: [
        const Text(
          'InnerSight and its card recognition model are available under the MIT License.',
        ),
        Link(
          uri: Uri.parse(
            const String.fromEnvironment(
              'INNERSIGHT_SOURCE_URL',
              defaultValue: 'https://github.com/morre95/InnerSight',
            ),
          ),
          target: LinkTarget.blank,
          builder: (context, followLink) => TextButton(
            onPressed: followLink,
            child: const Text('Get the source code'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        // Scrolls, as the advanced settings and the keyboard together need
        // more room than a phone has.
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'InnerSight',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  kIsWeb
                      ? 'Guess the card you hold while blindfolded. Press Space to hear '
                            'the card, use the arrow keys to rate your guess, then press Space to lock it in.'
                      : 'Guess the card you hold while blindfolded. Double-tap to hear '
                            'the card, swipe to rate your guess, then double-tap to lock it in.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
                const SizedBox(height: 32),
                Text(
                  '$_cardCount cards',
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge,
                ),
                Slider(
                  value: _cardCount.toDouble(),
                  min: 1,
                  max: maxCardCount.toDouble(),
                  divisions: maxCardCount - 1,
                  label: '$_cardCount',
                  onChanged: (value) => setState(() {
                    _cardCount = value.round();
                  }),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _openGuide,
                  icon: const Icon(Icons.record_voice_over_outlined),
                  label: const Text('Guide me through my first card'),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder(
                  valueListenable: _model,
                  builder: (_, model, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._buildStartControls(textTheme, model),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _showsAdvanced = !_showsAdvanced;
                        }),
                        icon: Icon(
                          _showsAdvanced
                              ? Icons.expand_less
                              : Icons.expand_more,
                        ),
                        label: const Text('Advanced'),
                      ),
                      if (_showsAdvanced) ...[
                        if (model.data case final cardModel?)
                          ..._buildAdvancedControls(textTheme, cardModel),
                        TextButton(
                          onPressed: _showSourceAndLicenses,
                          child: const Text('Source and licenses'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The buttons that open a screen, or what stands in for them while the
  /// model is loading or could not be loaded.
  List<Widget> _buildStartControls(
    TextTheme textTheme,
    AsyncSnapshot<CardModel> model,
  ) {
    final cardModel = model.data;
    if (cardModel != null) {
      return [
        FilledButton.icon(
          onPressed: () => _startGame(cardModel),
          icon: const Icon(Icons.play_arrow),
          label: const Text('Start game'),
        ),
      ];
    }
    if (model.hasError) {
      return [
        Text(
          'The card model could not be loaded.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _loadCardModel,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ];
    }
    return [
      const Center(child: CircularProgressIndicator()),
      const SizedBox(height: 12),
      Text(
        'Loading the card model...',
        textAlign: TextAlign.center,
        style: textTheme.bodyMedium,
      ),
    ];
  }

  /// What most players never need: how sure the model must be of a card,
  /// saying the result when a game ends, collecting the misread cards, and
  /// reading cards aloud without a game.
  List<Widget> _buildAdvancedControls(
    TextTheme textTheme,
    CardModel cardModel,
  ) {
    return [
      Text(
        'Read a card when ${(_minConfidence * 100).round()}% sure',
        textAlign: TextAlign.center,
        style: textTheme.bodyMedium,
      ),
      Slider(
        value: _minConfidence,
        min: lowestMinConfidence,
        max: highestMinConfidence,
        divisions: 14,
        onChanged: (value) => setState(() {
          _minConfidence = value;
        }),
      ),
      GameDisplaySwitch(
        preference: _hideGamePreview,
        title: 'Hide camera preview during games',
        subtitle: 'Show a black screen while the camera reads cards.',
      ),
      if (DimGameDisplay.isSupported)
        GameDisplaySwitch.dimming(
          preference: _dimDisplay,
          subtitle: 'Opening the game menu restores your usual brightness.',
        ),
      SwitchListTile(
        title: const Text('Say the result when a game is finished'),
        value: _speaksResult,
        onChanged: (value) => setState(() {
          _speaksResult = value;
        }),
      ),
      if (_collectSettings case final collectSettings?)
        CollectSettingsFields(
          settings: collectSettings,
          onChanged: _changeCollectSettings,
        ),
      FilledButton.tonalIcon(
        onPressed: () => _open(
          CameraRecognitionScreen(
            detector: cardModel.detector,
            config: cardModel.config,
            minConfidence: _minConfidence,
          ),
        ),
        icon: const Icon(Icons.volume_up),
        label: const Text('Just read cards aloud'),
      ),
    ];
  }
}
