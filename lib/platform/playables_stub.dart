/// Not running inside YouTube Playables: every call is a no-op.
abstract final class Playables {
  static bool get active => false;

  static void firstFrameReady() {}
  static void gameReady() {}

  /// The saved JSON from YouTube, or null when there is none (or outside
  /// Playables).
  static Future<String?> loadData() async => null;
  static Future<void> saveData(String data) async {}

  static void onPause(void Function() callback) {}
  static void onResume(void Function() callback) {}

  /// Whether game audio is allowed; true outside Playables.
  static bool get audioEnabled => true;
  static void onAudioEnabledChange(void Function(bool enabled) callback) {}
}
