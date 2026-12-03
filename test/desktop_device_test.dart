import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/input/player_intent.dart';
import 'package:umbra/platform/crazygames.dart';

/// On CrazyGames the platform says whether the player is on a desktop. A
/// desktop gets key names in the hints and no play buttons, until a finger
/// actually touches the screen (laptops with touchscreens).
void main() {
  test('a phone or unknown device keeps the touch buttons', () {
    final intent = PlayerIntent();
    expect(intent.hidesTouchButtons, isFalse);
    expect(intent.preferKeyboard, isFalse);
  });

  test('a desktop hides the play buttons and names keys before any key', () {
    final intent = PlayerIntent()..desktopDevice = true;
    expect(intent.hidesTouchButtons, isTrue);
    expect(intent.preferKeyboard, isTrue);
  });

  test('a mouse click on a desktop does not bring the buttons back', () {
    final intent = PlayerIntent()..desktopDevice = true;
    intent.noteScreenInput();
    expect(intent.hidesTouchButtons, isTrue);
    expect(intent.preferKeyboard, isTrue);
  });

  test('a finger on a desktop touchscreen brings the buttons back', () {
    final intent = PlayerIntent()..desktopDevice = true;
    intent.noteScreenInput(touch: true);
    expect(intent.hidesTouchButtons, isFalse);
    expect(intent.preferKeyboard, isFalse);
  });

  test(
    'outside CrazyGames the SDK is inactive and every call is safe',
    () async {
      await CrazyGames.init();
      expect(CrazyGames.active, isFalse);
      expect(CrazyGames.deviceType, isNull);
      expect(CrazyGames.muteAudio, isFalse);
      expect(CrazyGames.getItem('umbra.save'), isNull);
      CrazyGames.setItem('umbra.save', '{}');
      CrazyGames.gameplayStart();
      CrazyGames.gameplayStop();
      CrazyGames.reportCompletedPercentage(50);
    },
  );
}
