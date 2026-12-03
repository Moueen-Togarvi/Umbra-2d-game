import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'crazygames.dart';
import 'playables.dart';

/// Keeps the game's saves in the platform's cloud save instead of the
/// browser: YouTube Playables' `saveData`, or the CrazyGames Data module
/// (synced to the player's CrazyGames account, and kept by the SDK for
/// guests). On either platform the preferences live in memory (see
/// [restore]). Playables gets every change a second after it is made, and at
/// once when the game pauses; CrazyGames gets it at once, because its SDK
/// already batches writes. Elsewhere nothing here does anything.
abstract final class CloudSave {
  static const String _prefix = 'umbra.';

  /// The single Data module entry that holds every preference, as JSON.
  static const String crazyGamesKey = 'umbra.save';
  static bool _ready = false;
  static Timer? _timer;

  /// Before any preferences are read: fetches the cloud save and makes the
  /// preferences memory-only, so no progress is written to localStorage.
  static Future<void> restore() async {
    final String? raw;
    if (Playables.active) {
      raw = await Playables.loadData();
    } else if (CrazyGames.active) {
      raw = CrazyGames.getItem(crazyGamesKey);
    } else {
      return;
    }
    final values = <String, Object>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        for (final entry in data.entries) {
          final value = entry.value;
          if (entry.key.startsWith(_prefix) &&
              (value is String ||
                  value is bool ||
                  value is num ||
                  (value is List && value.every((e) => e is String)))) {
            values[entry.key] = value is List
                ? value.cast<String>().toList()
                : value as Object;
          }
        }
      } catch (_) {
        // A save from an unreadable version starts the player fresh.
      }
    }
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(values);
    // loadData has been called, so saveData is now allowed.
    _ready = true;
  }

  /// Called after each change to a save: sends everything a second later.
  static void schedule() {
    if (!_ready) return;
    _timer?.cancel();
    if (CrazyGames.active) {
      unawaited(flush());
      return;
    }
    _timer = Timer(const Duration(seconds: 1), () => unawaited(flush()));
  }

  /// Sends the saves now (on pause, or when the game closes).
  static Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    if (!_ready) return;
    final prefs = await SharedPreferences.getInstance();
    final data = <String, Object?>{
      for (final key in prefs.getKeys())
        if (key.startsWith(_prefix)) key: prefs.get(key),
    };
    final json = jsonEncode(data);
    if (CrazyGames.active) {
      CrazyGames.setItem(crazyGamesKey, json);
    } else {
      await Playables.saveData(json);
    }
  }
}
