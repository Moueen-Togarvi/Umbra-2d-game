import 'package:flame/components.dart';
import 'package:flutter/services.dart';

import 'player_intent.dart';

/// Translates raw keyboard events into a [PlayerIntent].
///
/// This is the only file in the project that knows a keyboard exists. It never
/// touches a physics body; it only writes intentions, which the [Player] entity
/// reads on its own schedule during the update loop.
///
/// It is a [Component] with no visual presence, added directly to the game so
/// that `HasKeyboardHandlerComponents` can route events to it.
class KeyboardInput extends Component with KeyboardHandler {
  KeyboardInput(this._intent, {this.onPause, this.onActivity});

  final PlayerIntent _intent;
  final void Function()? onPause;
  final void Function()? onActivity;

  /// Both WASD and the arrow keys, so the game feels right to either habit.
  static final Set<LogicalKeyboardKey> _leftKeys = {
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.keyA,
  };

  static final Set<LogicalKeyboardKey> _rightKeys = {
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.keyD,
  };

  static final Set<LogicalKeyboardKey> _jumpKeys = {
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.keyW,
  };

  /// LIMBO's single action button: grab, hold and pull.
  static final Set<LogicalKeyboardKey> _actionKeys = {
    LogicalKeyboardKey.keyE,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
  };

  /// Up jumps, and on a rope climbs.
  static final Set<LogicalKeyboardKey> _upKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.keyW,
  };

  /// Climbs down a rope and lets go of a ledge; on the ground, sits (held
  /// still) or crouches (held while moving).
  static final Set<LogicalKeyboardKey> _downKeys = {
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.arrowDown,
  };

  /// Slash, throw and dash.
  static final Set<LogicalKeyboardKey> _attackKeys = {
    LogicalKeyboardKey.keyJ,
    LogicalKeyboardKey.keyF,
  };
  static final Set<LogicalKeyboardKey> _throwKeys = {LogicalKeyboardKey.keyK};
  static final Set<LogicalKeyboardKey> _dashKeys = {
    LogicalKeyboardKey.keyL,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
  };

  static final Set<LogicalKeyboardKey> _otherKeys = {
    LogicalKeyboardKey.escape,
    LogicalKeyboardKey.keyR,
    LogicalKeyboardKey.keyM,
  };

  static bool _isGameKey(LogicalKeyboardKey key) =>
      _leftKeys.contains(key) ||
      _rightKeys.contains(key) ||
      _jumpKeys.contains(key) ||
      _actionKeys.contains(key) ||
      _downKeys.contains(key) ||
      _attackKeys.contains(key) ||
      _throwKeys.contains(key) ||
      _dashKeys.contains(key) ||
      _otherKeys.contains(key);

  @override
  bool onKeyEvent(KeyEvent event, Set<LogicalKeyboardKey> keysPressed) {
    // Horizontal movement is read from the full set of currently-held keys
    // rather than from this single event. That way, holding left and then
    // pressing and releasing right leaves the player still walking left, which
    // is what a player expects.
    final bool isMovingLeft = keysPressed.any(_leftKeys.contains);
    final bool isMovingRight = keysPressed.any(_rightKeys.contains);
    _intent.setKeyboardState(
      axis: (isMovingRight ? 1.0 : 0.0) - (isMovingLeft ? 1.0 : 0.0),
      jump: keysPressed.any(_jumpKeys.contains),
      interact: keysPressed.any(_actionKeys.contains),
      down: keysPressed.any(_downKeys.contains),
      sit: keysPressed.any(_downKeys.contains),
      up: keysPressed.any(_upKeys.contains),
      attack: keysPressed.any(_attackKeys.contains),
    );

    // Jump is edge-triggered, so only a genuine key-down counts. Checking for
    // KeyDownEvent specifically also excludes KeyRepeatEvent, which the OS
    // fires while a key is held and which would otherwise machine-gun jumps.
    if (event is KeyDownEvent && _jumpKeys.contains(event.logicalKey)) {
      _intent.requestJump(fromUp: _upKeys.contains(event.logicalKey));
    }
    if (event is KeyDownEvent && _attackKeys.contains(event.logicalKey)) {
      _intent.requestAttack();
    }
    if (event is KeyDownEvent && _throwKeys.contains(event.logicalKey)) {
      _intent.requestThrow();
    }
    if (event is KeyDownEvent && _dashKeys.contains(event.logicalKey)) {
      _intent.requestDash();
    }
    if (event is KeyDownEvent) {
      // Only the game's own keys mean a keyboard player: a phone's volume
      // buttons arrive as key presses too.
      if (_isGameKey(event.logicalKey)) _intent.noteKeyboard();
      onActivity?.call();
      switch (event.logicalKey) {
        case LogicalKeyboardKey.keyR:
          _intent.requestReset();
        case LogicalKeyboardKey.f1:
          _intent.requestDebugToggle();
        case LogicalKeyboardKey.keyN:
          _intent.requestKnockdown();
        case LogicalKeyboardKey.keyM:
          _intent.requestAudioToggle();
        case LogicalKeyboardKey.escape:
          onPause?.call();
      }
    }

    // Returning true lets the event continue to other handlers. Nothing else
    // consumes keys yet, but blocking propagation here would be a confusing
    // thing to debug later.
    return true;
  }
}
