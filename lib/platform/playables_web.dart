import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// The YouTube Playables SDK, reached through the `ytgame` global that the
/// script in web/index.html provides. Every call is guarded: a missing SDK,
/// or one that throws, leaves the game running as a plain web page.
abstract final class Playables {
  static JSObject? get _yt {
    final global = globalContext;
    if (!global.hasProperty('ytgame'.toJS).toDart) return null;
    final value = global.getProperty<JSObject?>('ytgame'.toJS);
    return value;
  }

  static JSObject? _part(String name) {
    try {
      return _yt?.getProperty<JSObject?>(name.toJS);
    } catch (_) {
      return null;
    }
  }

  static bool get active {
    try {
      return _yt?.getProperty<JSBoolean?>('IN_PLAYABLES_ENV'.toJS)?.toDart ??
          false;
    } catch (_) {
      return false;
    }
  }

  static void _call(String part, String method, [JSAny? arg]) {
    try {
      final target = _part(part);
      if (target == null) return;
      if (arg == null) {
        target.callMethod<JSAny?>(method.toJS);
      } else {
        target.callMethod<JSAny?>(method.toJS, arg);
      }
    } catch (_) {
      // The SDK is best-effort; a failed call must not stop the game.
    }
  }

  static void firstFrameReady() => _call('game', 'firstFrameReady');
  static void gameReady() => _call('game', 'gameReady');

  static Future<String?> loadData() async {
    try {
      final target = _part('game');
      if (target == null) return null;
      final JSString? data = await target
          .callMethod<JSPromise<JSString?>>('loadData'.toJS)
          .toDart;
      return data?.toDart;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveData(String data) async {
    try {
      final target = _part('game');
      if (target == null) return;
      await target
          .callMethod<JSPromise<JSAny?>>('saveData'.toJS, data.toJS)
          .toDart;
    } catch (_) {
      // A rejected save (too big, or before loadData) is logged by the SDK.
    }
  }

  static void onPause(void Function() callback) =>
      _call('system', 'onPause', (() => callback()).toJS);

  static void onResume(void Function() callback) =>
      _call('system', 'onResume', (() => callback()).toJS);

  static bool get audioEnabled {
    try {
      return _part(
            'system',
          )?.callMethod<JSBoolean?>('isAudioEnabled'.toJS)?.toDart ??
          true;
    } catch (_) {
      return true;
    }
  }

  static void onAudioEnabledChange(void Function(bool enabled) callback) =>
      _call(
        'system',
        'onAudioEnabledChange',
        ((JSBoolean v) => callback(v.toDart)).toJS,
      );
}
