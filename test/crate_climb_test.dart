import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/config/game_config.dart';
import 'package:umbra/entities/physics_props.dart';
import 'package:umbra/entities/player.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/world/level.dart';

/// Getting up onto a crate as tall as the jump, the way players try it:
/// standing beside it, a step back, and at a run.
void main() {
  Future<(UmbraGame, Player, PhysicsCrate, double)> boot(
    WidgetTester tester,
  ) async {
    final game = UmbraGame();
    await tester.pumpWidget(GameWidget(game: game));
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
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    game.pauseEngine();
    addTearDown(() {
      game.pauseEngine();
      if (game.world.physicsWorld.isValid) game.world.physicsWorld.destroy();
    });
    final level = game.world.descendants().whereType<Level>().single;
    const crateX = 3.3;
    final ground = level.terrain.heightAt(crateX)!;
    final crate = PhysicsCrate(
      position: Vector2(crateX, ground - .5),
      size: Vector2.all(1),
      massKg: 28,
    );
    await game.world.add(crate);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      game.update(1 / 60);
    }
    final player = game.world.descendants().whereType<Player>().single;
    return (game, player, crate, ground);
  }

  bool onTop(Player p, PhysicsCrate c) {
    // Measured from the crate as it lies now (a bump can tilt it a little).
    final box = c.body.shapes.first.aabb;
    final feet = p.body.position.y + GameConfig.playerHeight / 2;
    return p.isOnGround &&
        feet < box.lowerBound.y + .25 &&
        p.body.position.x > box.lowerBound.x - .1 &&
        p.body.position.x < box.upperBound.x + .1;
  }

  Future<bool> attempt(
    WidgetTester tester, {
    required double from,
    required double jumpAt,
  }) async {
    final (game, player, crate, ground) = await boot(tester);
    player.teleportTo(Vector2(from, ground - GameConfig.playerHeight / 2));
    for (var i = 0; i < 40; i++) {
      game.update(1 / 60);
    }
    final face = crate.body.position.x - .5;
    game.intent.setKeyboardState(axis: 1);
    var jumped = false;
    for (var i = 0; i < 240; i++) {
      if (!jumped && face - player.body.position.x <= jumpAt) {
        game.intent.requestJump();
        jumped = true;
      }
      game.update(1 / 60);
      // Up on it: let go, as a player would.
      if (jumped && i > 10 && onTop(player, crate)) break;
    }
    game.intent.setKeyboardState(axis: 0);
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
    return onTop(player, crate);
  }

  testWidgets('standing right beside a crate, a jump gets him on top', (
    tester,
  ) async {
    // He walks into it and stops against it, then jumps.
    expect(await attempt(tester, from: 2.2, jumpAt: .3), isTrue);
  });

  testWidgets('a step back from a crate, a jump gets him on top', (
    tester,
  ) async {
    expect(await attempt(tester, from: 1.9, jumpAt: .7), isTrue);
  });

  testWidgets('at a run, a jump gets him on top', (tester) async {
    expect(await attempt(tester, from: .6, jumpAt: .9), isTrue);
  });
}
