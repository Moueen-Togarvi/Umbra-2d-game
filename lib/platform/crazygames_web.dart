import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// The CrazyGames SDK v3, reached through `window.CrazyGames.SDK`, which the
/// script added to index.html by `tool/playables/package.sh crazygames`
/// provides. The SDK is used only after `init()` resolves and only in its
/// `crazygames` or `local` environment; elsewhere (`disabled`) its calls
/// throw, so they are never made. Every call is guarded: a missing SDK, or one
/// that throws, leaves the game running as a plain web page.
abstract final class CrazyGames {
  static JSObject? _sdk;

  static bool get active => _sdk != null;

  static JSObject? _findSdk() {
    final global = globalContext;
    if (!global.hasProperty('CrazyGames'.toJS).toDart) return null;
    final root = global.getProperty<JSObject?>('CrazyGames'.toJS);
    if (root == null || !root.hasProperty('SDK'.toJS).toDart) return null;
    return root.getProperty<JSObject?>('SDK'.toJS);
  }

  /// Initialises the SDK (which also preloads the Data module's saves).
  /// Gives up after a few seconds so a blocked SDK never holds the game back.
  static Future<void> init() async {
    try {
      final sdk = _findSdk();
      if (sdk == null) return;
      await sdk
          .callMethod<JSPromise<JSAny?>>('init'.toJS)
          .toDart
          .timeout(const Duration(seconds: 8));
      final env = sdk.getProperty<JSString?>('environment'.toJS)?.toDart;
      if (env == 'crazygames' || env == 'local') _sdk = sdk;
    } catch (_) {
      _sdk = null;
    }
  }

  static JSObject? _module(String name) {
    try {
      return _sdk?.getProperty<JSObject?>(name.toJS);
    } catch (_) {
      return null;
    }
  }

  static void _call(String module, String method, [JSAny? arg]) {
    try {
      final target = _module(module);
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

  static void loadingStart() => _call('game', 'loadingStart');
  static void loadingStop() => _call('game', 'loadingStop');
  static void gameplayStart() => _call('game', 'gameplayStart');
  static void gameplayStop() => _call('game', 'gameplayStop');

  static void reportCompletedPercentage(int percent) => _call(
    'game',
    'reportGameCompletedPercentage',
    percent.clamp(0, 100).toJS,
  );

  static String? getItem(String key) {
    try {
      return _module(
        'data',
      )?.callMethod<JSString?>('getItem'.toJS, key.toJS)?.toDart;
    } catch (_) {
      return null;
    }
  }

  static void setItem(String key, String value) {
    try {
      _module('data')?.callMethod<JSAny?>('setItem'.toJS, key.toJS, value.toJS);
    } catch (_) {
      // Over the 1 MB limit, or the module is off: the SDK logs why.
    }
  }

  static bool get muteAudio {
    try {
      final settings = _module('game')?.getProperty<JSObject?>('settings'.toJS);
      return settings?.getProperty<JSBoolean?>('muteAudio'.toJS)?.toDart ??
          false;
    } catch (_) {
      return false;
    }
  }

  static void onSettingsChange(void Function() callback) => _call(
    'game',
    'addSettingsChangeListener',
    ((JSAny? _) => callback()).toJS,
  );

  /// 'desktop', 'tablet' or 'mobile' from `user.systemInfo.device.type`.
  static String? get deviceType {
    try {
      final info = _module('user')?.getProperty<JSObject?>('systemInfo'.toJS);
      final device = info?.getProperty<JSObject?>('device'.toJS);
      return device?.getProperty<JSString?>('type'.toJS)?.toDart;
    } catch (_) {
      return null;
    }
  }
}
