import 'package:shared_preferences/shared_preferences.dart';

/// Keeps, from one start of the app to the next, whether the player has yet
/// to try the card game. The home screen points such a player to the guide.
class NewPlayerStore {
  static const String _hasTriedCardGameKey = 'home.has_tried_card_game';

  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  /// True until [rememberCardGameTried] is called on this phone or browser.
  Future<bool> isNewPlayer() async =>
      !(await _preferences.getBool(_hasTriedCardGameKey) ?? false);

  /// To call when the player opens the first-card guide or starts a card game.
  Future<void> rememberCardGameTried() =>
      _preferences.setBool(_hasTriedCardGameKey, true);
}
