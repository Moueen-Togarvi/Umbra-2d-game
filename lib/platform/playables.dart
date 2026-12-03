library;

/// YouTube Playables SDK (`ytgame`), the web game API. Outside Playables
/// (any other browser, or the native apps) every call here does nothing and
/// [active] is false, so the game behaves as it always has.
///
/// The platform file is chosen at compile time: `playables_web.dart` talks to
/// the SDK, `playables_stub.dart` is the no-op used everywhere else.
export 'playables_stub.dart' if (dart.library.js_interop) 'playables_web.dart';
