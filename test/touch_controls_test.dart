import 'package:flame/game.dart';
import 'package:flame/input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/entities/physics_props.dart';
import 'package:umbra/config/game_config.dart';
import 'package:umbra/entities/player.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/ui/pause_screen.dart';

/// Checks the on-screen controls, which are the only way to play on a phone.
///
/// These drive the real HUD buttons by their real screen positions rather than
/// poking [PlayerIntent] directly, so they cover the whole chain: touch ->
/// button -> intent -> physics. If the buttons were mispositioned, off-screen,
/// or not receiving taps, these fail.
void main() {
  /// A landscape phone, in logical pixels. Roughly a 20:9 device.
  final phoneSize = Vector2(800, 360);

  Future<void> advance(WidgetTester tester, int frames) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  Future<(UmbraGame, Player, List<HudButtonComponent>)> boot(
    WidgetTester tester, {
    bool debugTools = false,
  }) async {
    tester.view.physicalSize = phoneSize.toSize();
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final game = UmbraGame(debugTools: debugTools);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: phoneSize.toSize()),
        child: MaterialApp(
          home: GameWidget<UmbraGame>(
            game: game,
            overlayBuilderMap: {
              UmbraGame.pauseOverlay: (context, game) =>
                  PauseScreen(game: game),
            },
          ),
        ),
      ),
    );
    for (
      var i = 0;
      i < 20 && game.world.descendants().whereType<Player>().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await advance(tester, 30);

    final buttons = game.camera.viewport.children
        .whereType<HudButtonComponent>()
        .toList();
    final player = game.world.descendants().whereType<Player>().single;
    addTearDown(() {
      game.pauseEngine();
      if (game.world.physicsWorld.isValid) game.world.physicsWorld.destroy();
    });
    return (game, player, buttons);
  }

  /// Walking, jump and sit, the fight's three, grab, rope controls, pause,
  /// then development buttons.
  const int walkLeft = 0;
  const int walkRight = 1;
  const int jump = 2;
  const int sit = 3;
  const int attack = 4;
  const int throwStar = 5;
  const int dash = 6;
  const int grab = 7;
  const int climbUp = 8;
  const int climbDown = 9;
  const int pause = 10;
  const int debugToggle = 11;
  const int reset = 12;
  const int knockdown = 13;

  testWidgets('mobile actions mount into the camera viewport', (tester) async {
    final (game, _, buttons) = await boot(tester);
    expect(
      buttons,
      hasLength(11),
      reason: 'movement, slash, throw, dash, grab, rope climbing and pause',
    );
    buttons[attack].onPressed!();
    expect(game.intent.consumeAttackRequest(), isTrue);
    buttons[attack].onReleased!();
    buttons[throwStar].onPressed!();
    expect(game.intent.consumeThrowRequest(), isTrue);
    buttons[dash].onPressed!();
    expect(game.intent.consumeDashRequest(), isTrue);
    // Every play button shows at all times during play (2026-11-27).
    expect(buttons[grab].containsLocalPoint(buttons[grab].size / 2), isTrue);
  });

  testWidgets('pause opens controls and resume returns to play', (
    tester,
  ) async {
    final (game, _, buttons) = await boot(tester);
    final tap = await tester.startGesture(
      buttons[pause].absoluteCenter.toOffset(),
    );
    await tester.pump();
    await tap.up();
    expect(game.isGameplayPaused, isTrue);
    expect(find.text('UMBRA · PAUSED'), findsOneWidget);
    await tester.tap(find.text('RESUME'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(game.isGameplayPaused, isFalse);
  });

  testWidgets('paused settings resize controls and pause cancels held input', (
    tester,
  ) async {
    final (game, _, oldButtons) = await boot(tester);
    final touch = await tester.startGesture(
      oldButtons[walkRight].absoluteCenter.toOffset(),
    );
    await advance(tester, 4);
    game.pauseGameplay();
    await tester.pump();
    expect(game.intent.horizontalAxis, 0);
    expect(
      oldButtons[walkRight].containsLocalPoint(oldButtons[walkRight].size / 2),
      isFalse,
    );
    game.settings.set('controlsScale', 1.2);
    game.settings.set('controlsOpacity', .4);
    await touch.up();
    await tester.tap(find.text('RESUME'));
    await advance(tester, 5);
    final resized = game.camera.viewport.children
        .whereType<HudButtonComponent>()
        .toList();
    expect(resized, hasLength(11));
    expect(
      resized[0].size.x,
      closeTo(GameConfig.controlButtonDiameterPx * 1.2, .01),
    );
    final move = await tester.startGesture(
      resized[walkRight].absoluteCenter.toOffset(),
    );
    await advance(tester, 4);
    expect(game.intent.horizontalAxis, 1);
    await move.up();
    await advance(tester, 2);
    expect(game.intent.horizontalAxis, 0);
  });

  testWidgets('saved control positions rebuild the HUD in place', (
    tester,
  ) async {
    final (game, _, _) = await boot(tester);
    await game.settings.saveControlPositions({
      'left': const Offset(.15, .75),
      'jump': const Offset(.85, .8),
    });
    game.settings.setFlag('leftHanded', true);
    await advance(tester, 6);
    final moved = game.camera.viewport.children
        .whereType<HudButtonComponent>()
        .toList();
    expect(moved[walkLeft].absoluteCenter.x, closeTo(120, 1));
    expect(moved[jump].absoluteCenter.x, closeTo(680, 1));
    expect(moved[jump].absoluteCenter.y, closeTo(288, 1));
  });

  testWidgets('climb buttons show at all times and climb a held rope', (
    tester,
  ) async {
    final (game, player, buttons) = await boot(tester);
    for (final climb in [climbUp, climbDown]) {
      expect(
        buttons[climb].containsLocalPoint(buttons[climb].size / 2),
        isTrue,
      );
    }
    final rope = game.world.descendants().whereType<SwingRope>().single;
    player.teleportTo(rope.grip + Vector2(0, GameConfig.playerHeight * 0.40));
    await advance(tester, 4);
    expect(player.isOnRope, isTrue);
    for (final climb in [climbUp, climbDown]) {
      expect(
        buttons[climb].containsLocalPoint(buttons[climb].size / 2),
        isTrue,
      );
    }
    // Holding ˄ climbs.
    final before = rope.holdLength;
    final up = await tester.startGesture(
      buttons[climbUp].absoluteCenter.toOffset(),
    );
    await advance(tester, 30);
    await up.up();
    expect(rope.holdLength, lessThan(before - 0.2));
  });

  testWidgets('development builds add the debug buttons', (tester) async {
    final (_, _, buttons) = await boot(tester, debugTools: true);
    expect(buttons, hasLength(15));
  });

  testWidgets('controls sit on screen, along the bottom, thumbs apart', (
    tester,
  ) async {
    final (game, _, buttons) = await boot(tester, debugTools: true);
    final viewport = game.camera.viewport.virtualSize;

    for (final button in buttons) {
      final rect = button.toRect();
      expect(
        rect.left >= 0 && rect.right <= viewport.x,
        isTrue,
        reason: 'button is off screen horizontally: $rect in $viewport',
      );
      expect(
        rect.bottom <= viewport.y,
        isTrue,
        reason: 'button hangs below the screen: $rect in $viewport',
      );
    }
    for (final button in buttons.take(5)) {
      expect(button.toRect().center.dy, greaterThan(viewport.y / 2));
    }
    // Round buttons on an arc: their discs, not their square bounds, must
    // keep apart.
    for (var a = 0; a < buttons.length; a++) {
      for (var b = a + 1; b < buttons.length; b++) {
        final gap =
            (buttons[a].absoluteCenter - buttons[b].absoluteCenter).length;
        expect(
          gap,
          greaterThanOrEqualTo((buttons[a].size.x + buttons[b].size.x) / 2),
          reason: 'buttons $a and $b overlap',
        );
      }
    }

    // Walk buttons on the left, jump and sit on the right.
    expect(buttons[walkLeft].toRect().right, lessThan(viewport.x / 2));
    expect(buttons[jump].toRect().left, greaterThan(viewport.x / 2));
    expect(buttons[sit].toRect().left, greaterThan(viewport.x / 2));
    expect(
      buttons[walkLeft].toRect().overlaps(buttons[walkRight].toRect()),
      isFalse,
    );
  });

  testWidgets('holding the walk buttons moves the player both ways', (
    tester,
  ) async {
    final (_, player, buttons) = await boot(tester);
    final startX = player.body.position.x;

    // Press and hold walk-right.
    final rightGesture = await tester.startGesture(
      buttons[walkRight].absolutePosition.toOffset(),
    );
    await advance(tester, 30);
    expect(player.body.position.x, greaterThan(startX));

    await rightGesture.up();
    await advance(tester, 10);
    expect(
      player.body.linearVelocity.x.abs(),
      lessThan(0.1),
      reason: 'releasing the button should stop the player',
    );

    // And back the other way.
    final afterRightX = player.body.position.x;
    final leftGesture = await tester.startGesture(
      buttons[walkLeft].absolutePosition.toOffset(),
    );
    await advance(tester, 30);
    expect(player.body.position.x, lessThan(afterRightX));
    await leftGesture.up();
  });

  testWidgets('the jump button gets the player off the ground', (tester) async {
    final (_, player, buttons) = await boot(tester);
    final restingY = player.body.position.y;

    final tap = await tester.startGesture(
      buttons[jump].absolutePosition.toOffset(),
    );
    await advance(tester, 10);
    await tap.up();

    expect(player.isOnGround, isFalse);
    expect(
      player.body.position.y,
      lessThan(restingY),
      reason: 'smaller y is higher up',
    );
  });

  testWidgets('walking and jumping work at the same time (multi-touch)', (
    tester,
  ) async {
    final (_, player, buttons) = await boot(tester);
    final startX = player.body.position.x;

    // Thumb one holds walk-right...
    final walk = await tester.startGesture(
      buttons[walkRight].absolutePosition.toOffset(),
      pointer: 1,
    );
    await advance(tester, 5);

    // ...thumb two taps jump. This is the case a single-pointer implementation
    // would break.
    final leap = await tester.startGesture(
      buttons[jump].absolutePosition.toOffset(),
      pointer: 2,
    );
    await advance(tester, 10);
    await leap.up();

    expect(player.isOnGround, isFalse, reason: 'should have jumped');
    expect(
      player.body.position.x,
      greaterThan(startX),
      reason: 'should still be moving right while airborne',
    );

    await walk.up();
  });

  testWidgets('releasing one walk button keeps the other one held', (
    tester,
  ) async {
    final (_, player, buttons) = await boot(tester);

    // Hold left, then tap right and let go. Left is still down, so the player
    // must resume walking left rather than stopping.
    final left = await tester.startGesture(
      buttons[walkLeft].absolutePosition.toOffset(),
      pointer: 1,
    );
    await advance(tester, 5);

    final right = await tester.startGesture(
      buttons[walkRight].absolutePosition.toOffset(),
      pointer: 2,
    );
    await advance(tester, 5);
    await right.up();
    await advance(tester, 10);

    expect(
      player.body.linearVelocity.x,
      lessThan(-GameConfig.moveSpeedMetersPerSecond / 2),
      reason: 'left is still held, so the player should be walking left',
    );

    await left.up();
  });

  testWidgets('one running speed, and lifecycle clears touch holds', (
    tester,
  ) async {
    final (game, player, buttons) = await boot(tester);
    final walk = await tester.startGesture(
      buttons[walkRight].absoluteCenter.toOffset(),
    );
    await advance(tester, 30);
    expect(
      player.body.linearVelocity.x,
      closeTo(GameConfig.moveSpeedMetersPerSecond, 0.1),
    );
    game.lifecycleStateChange(AppLifecycleState.paused);
    game.lifecycleStateChange(AppLifecycleState.resumed);
    // Back in the app, he waits on the pause menu.
    expect(game.isGameplayPaused, isTrue);
    game.resumeGameplay();
    await advance(tester, 30);
    expect(player.body.linearVelocity.x.abs(), lessThan(0.1));
    await walk.up();
  });

  testWidgets('drag cancellation releases walk input', (tester) async {
    final (_, player, buttons) = await boot(tester);
    final walk = await tester.startGesture(
      buttons[walkRight].absoluteCenter.toOffset(),
    );
    await advance(tester, 10);
    await walk.cancel();
    await advance(tester, 20);
    expect(player.body.linearVelocity.x.abs(), lessThan(0.1));
  });

  testWidgets(
    'debug toggle draws native geometry and reset returns to checkpoint',
    (tester) async {
      final (game, player, buttons) = await boot(tester, debugTools: true);
      for (final hidden in [reset, knockdown]) {
        expect(
          buttons[hidden].containsLocalPoint(buttons[hidden].size / 2),
          isFalse,
        );
      }
      await tester.tapAt(buttons[debugToggle].absoluteCenter.toOffset());
      await advance(tester, 5);
      expect(game.debugVisible && player.debugEnabled, isTrue);
      expect(tester.takeException(), isNull);
      final walk = await tester.startGesture(
        buttons[walkRight].absoluteCenter.toOffset(),
      );
      await advance(tester, 15);
      await walk.up();
      await tester.tapAt(buttons[reset].absoluteCenter.toOffset());
      await advance(tester, 5);
      expect(
        player.body.position.x,
        closeTo(game.checkpoints.activeCheckpoint.x, 0.02),
      );
      await tester.tapAt(buttons[debugToggle].absoluteCenter.toOffset());
      await advance(tester, 5);
      expect(game.debugVisible || player.debugEnabled, isFalse);
    },
  );
}
