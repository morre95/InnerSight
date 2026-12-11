import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Dims the Android window while the playing surface is in the foreground.
class DimGameDisplay extends StatefulWidget {
  const DimGameDisplay({super.key, required this.enabled, required this.child});

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  final bool enabled;
  final Widget child;

  @override
  State<DimGameDisplay> createState() => _DimGameDisplayState();
}

class _DimGameDisplayState extends State<DimGameDisplay>
    with WidgetsBindingObserver {
  static const _channel = MethodChannel('innersight/game_display');
  bool _isCurrentRoute = false;
  bool _dimmed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The game stops being the current route when its controls open.
    _isCurrentRoute = ModalRoute.isCurrentOf(context) == true;
    _updateBrightness(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didUpdateWidget(DimGameDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _updateBrightness(WidgetsBinding.instance.lifecycleState);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _updateBrightness(state);
  }

  void _updateBrightness(AppLifecycleState? state) {
    _setDimmed(
      widget.enabled && _isCurrentRoute && state == AppLifecycleState.resumed,
    );
  }

  void _setDimmed(bool dimmed) {
    if (_dimmed == dimmed) return;
    _dimmed = dimmed;
    unawaited(_applyBrightness(dimmed));
  }

  Future<void> _applyBrightness(bool dimmed) async {
    try {
      await _channel.invokeMethod<void>(dimmed ? 'dim' : 'restore');
    } on PlatformException catch (error) {
      debugPrint('Could not change game brightness: $error');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setDimmed(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
