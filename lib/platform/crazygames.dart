library;

/// CrazyGames HTML5 SDK v3 (`window.CrazyGames.SDK`). Outside CrazyGames
/// (any other site, the native apps, or a page without the SDK script) every
/// call here does nothing and [active] is false.
///
/// The platform file is chosen at compile time: `crazygames_web.dart` talks
/// to the SDK, `crazygames_stub.dart` is the no-op used everywhere else.
export 'crazygames_stub.dart'
    if (dart.library.js_interop) 'crazygames_web.dart';
