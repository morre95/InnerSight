import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A display option shared by the home screen and an active game.
class GameDisplayPreference extends ChangeNotifier {
  GameDisplayPreference.hidePreview() : _key = 'game.hide_camera_preview';
  GameDisplayPreference.dimming() : _key = 'game.dim_display';

  final String _key;
  late final _preferences = SharedPreferencesAsync();
  bool _enabled = true;
  bool _saving = false;
  bool _disposed = false;

  bool get enabled => _enabled;
  bool get saving => _saving;

  Future<void> load() async {
    try {
      _enabled = await _preferences.getBool(_key) ?? true;
      if (!_disposed) notifyListeners();
    } catch (error) {
      debugPrint('Could not read $_key: $error');
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_saving || _enabled == value) return;
    _enabled = value;
    _saving = true;
    notifyListeners();
    try {
      await _preferences.setBool(_key, value);
    } finally {
      _saving = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class GameDisplaySwitch extends StatelessWidget {
  const GameDisplaySwitch({
    super.key,
    required this.preference,
    required this.title,
    this.subtitle,
  });

  const GameDisplaySwitch.dimming({
    super.key,
    required this.preference,
    this.subtitle,
  }) : title = 'Dim screen during games';

  final GameDisplayPreference preference;
  final String title;
  final String? subtitle;

  Future<void> _change(BuildContext context, bool value) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await preference.setEnabled(value);
    } catch (error) {
      debugPrint('Could not save $title: $error');
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not save the display setting for next time.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: preference,
    builder: (context, _) => SwitchListTile(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: preference.enabled,
      onChanged: preference.saving ? null : (value) => _change(context, value),
    ),
  );
}
