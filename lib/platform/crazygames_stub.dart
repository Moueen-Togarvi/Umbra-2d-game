/// Not running on CrazyGames: every call is a no-op.
abstract final class CrazyGames {
  static bool get active => false;

  static Future<void> init() async {}

  static void loadingStart() {}
  static void loadingStop() {}
  static void gameplayStart() {}
  static void gameplayStop() {}
  static void reportCompletedPercentage(int percent) {}

  /// The saved string under [key] in the Data module, or null.
  static String? getItem(String key) => null;
  static void setItem(String key, String value) {}

  /// Whether CrazyGames asks the game to be silent; false outside it.
  static bool get muteAudio => false;
  static void onSettingsChange(void Function() callback) {}

  /// 'desktop', 'tablet' or 'mobile' from CrazyGames' device detection, or
  /// null outside CrazyGames.
  static String? get deviceType => null;
}
