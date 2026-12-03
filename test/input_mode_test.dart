import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/input/keyboard_input.dart';
import 'package:umbra/input/player_intent.dart';

KeyDownEvent _down(LogicalKeyboardKey key, PhysicalKeyboardKey physical) =>
    KeyDownEvent(
      physicalKey: physical,
      logicalKey: key,
      timeStamp: Duration.zero,
    );

void main() {
  test("a phone's volume button does not count as a keyboard player", () {
    final intent = PlayerIntent();
    final keys = KeyboardInput(intent);
    keys.onKeyEvent(
      _down(LogicalKeyboardKey.audioVolumeUp, PhysicalKeyboardKey.audioVolumeUp),
      {LogicalKeyboardKey.audioVolumeUp},
    );
    expect(intent.keyboardUsed, isFalse);
    expect(intent.preferKeyboard, isFalse);
  });

  test('a game key makes a keyboard player, until the screen is used', () {
    final intent = PlayerIntent();
    final keys = KeyboardInput(intent);
    keys.onKeyEvent(
      _down(LogicalKeyboardKey.keyJ, PhysicalKeyboardKey.keyJ),
      {LogicalKeyboardKey.keyJ},
    );
    expect(intent.preferKeyboard, isTrue);
    // A mouse click brings the touch buttons back.
    intent.noteScreenInput();
    expect(intent.preferKeyboard, isFalse);
  });

  test('on a touch device the buttons stay whatever keys arrive', () {
    final intent = PlayerIntent()..noteScreenInput(touch: true);
    final keys = KeyboardInput(intent);
    keys.onKeyEvent(
      _down(LogicalKeyboardKey.space, PhysicalKeyboardKey.space),
      {LogicalKeyboardKey.space},
    );
    expect(intent.keyboardUsed, isTrue);
    expect(intent.preferKeyboard, isFalse);
  });
}
