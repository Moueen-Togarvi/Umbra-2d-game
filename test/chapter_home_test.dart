import 'support/route_pilot.dart';
import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/home.dart';
import 'package:umbra/character/character_interactions.dart';
import 'package:umbra/config/game_config.dart';
import 'package:umbra/entities/weapon_pickup.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/render/scenery.dart';
import 'package:umbra/story/progress_store.dart';
import 'package:umbra/story/vampire.dart';

void main() {
  Future<UmbraGame> boot(WidgetTester tester, {ProgressStore? progress}) async {
    final game = UmbraGame(
      campaign: true,
      progress: progress ?? ProgressStore.memory(),
    );
    await tester.pumpWidget(GameWidget(game: game));
    for (var i = 0; i < 60 && game.stage?.isLoaded != true; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    game.pauseEngine();
    addTearDown(() {
      game.pauseEngine();
      if (game.world.physicsWorld.isValid) game.world.physicsWorld.destroy();
    });
    return game;
  }

  void step(UmbraGame game, double seconds) {
    for (var i = 0; i < (seconds * 60).round(); i++) {
      driveExtension(game);
      game.update(1 / 60);
    }
  }

  testWidgets('the title waits on the first scene with the boy indoors', (
    tester,
  ) async {
    final game = await boot(tester);
    step(game, 3);
    final home = game.stage! as HomeChapter;
    expect(home.descendants().whereType<KitPickup>(), hasLength(2));
    expect(home.descendants().whereType<TrainingEffigy>(), hasLength(1));
    expect(home.descendants().whereType<Vampire>(), hasLength(2));
    expect(game.director!.showingTitle, isTrue);
    expect(home.player.hidden, isTrue);
    expect(game.intent.isScripted, isTrue);
    expect(game.blackness, lessThan(0.01));
    // Keys do nothing behind the title.
    final double x = home.player.body.position.x;
    game.intent.setKeyboardState(axis: 1);
    step(game, 1);
    expect(home.player.body.position.x, closeTo(x, 0.05));
    game.intent.setKeyboardState(axis: 0);
  });

  testWidgets('the opening: the door bursts open, he runs out, she reaches '
      'after him, and he is given the controls', (tester) async {
    final game = await boot(tester);
    step(game, 3);
    final home = game.stage! as HomeChapter;
    game.director!.begin();
    double widest = 0, reach = 0;
    var seenOut = false;
    for (var i = 0; i < 60 * 20 && game.intent.isScripted; i++) {
      driveExtension(game);
      game.update(1 / 60);
      widest = widest < home.cottage.doorAngle
          ? home.cottage.doorAngle
          : widest;
      reach = reach < home.cottage.mother.reach
          ? home.cottage.mother.reach
          : reach;
      seenOut |= !home.player.hidden;
    }
    expect(game.intent.isScripted, isFalse, reason: 'controls handed back');
    expect(seenOut, isTrue);
    expect(widest, greaterThan(1.4), reason: 'the door was thrown open');
    // It stays open: the hinges are stiff and it only bounces a little.
    expect(home.cottage.doorAngle, greaterThan(1.3));
    expect(reach, 1);
    expect(home.player.body.position.x, greaterThan(14));
    expect(home.cameraFocus, isNull, reason: 'the camera follows him again');
  });

  testWidgets('the yard gives each thing its own ground', (tester) async {
    final game = await boot(tester);
    step(game, 3);
    final home = game.stage! as HomeChapter;
    final xs = <String, double>{
      for (final p in home.descendants().whereType<SceneryProp>())
        if (p.depth >= .85 && p.x < 60) p.image: p.x,
      'stump': UmbraGame.swordStumpX,
      'dummy': UmbraGame.dummyX,
      'pouch': UmbraGame.starPouchX,
    };
    final names = xs.keys.toList();
    for (var a = 0; a < names.length; a++) {
      for (var b = a + 1; b < names.length; b++) {
        expect(
          (xs[names[a]]! - xs[names[b]]!).abs(),
          greaterThan(1.6),
          reason: '${names[a]} and ${names[b]} crowd one spot',
        );
      }
    }
  });

  testWidgets('Chapter 1 always teaches the sword and stars again', (
    tester,
  ) async {
    final progress = ProgressStore.memory();
    await progress.saveWeaponState(
      tiers: const {'sword': 1, 'shuriken': 1},
      equipped: const [null, null, null],
      activeSlot: 0,
    );
    final game = await boot(tester, progress: progress);
    final home = game.stage! as HomeChapter;
    expect(home.descendants().whereType<KitPickup>(), hasLength(2));
    expect(home.descendants().whereType<TrainingEffigy>(), hasLength(1));
    expect(home.descendants().whereType<Vampire>(), hasLength(2));
    expect(game.kit.hasSword, isFalse);
    expect(game.kit.hasShuriken, isFalse);
  });

  testWidgets('chapter one can be played from the door to the forest', (
    tester,
  ) async {
    final game = await boot(tester);
    step(game, 3);
    final home = game.stage! as HomeChapter;
    game.director!.begin();
    for (var i = 0; i < 60 * 20 && game.intent.isScripted; i++) {
      driveExtension(game);
      game.update(1 / 60);
    }
    final player = home.player;
    final intent = game.intent;
    final jumped = <String>{};
    var climbedWall = false, swung = false, rodePlank = false;
    double reached = 0;
    double releaseCooldown = 0;
    double attackCooldown = 0;

    void jump(String what) {
      jumped.add(what);
      intent.requestJump();
    }

    for (var i = 0; i < 60 * 900 && !home.isComplete; i++) {
      intent.setKeyboardState(axis: 1);
      releaseCooldown -= 1 / 60;
      attackCooldown -= 1 / 60;
      final double x = player.body.position.x;
      final double feet = player.body.position.y + GameConfig.playerHeight / 2;
      final bool grounded = player.isOnGround;
      final mode = player.interactions.mode;
      if (!intent.isScripted) {
        if (((x > 23 && x < 25.2) || (x > 37.5 && x < 61)) &&
            attackCooldown <= 0) {
          intent.requestAttack();
          attackCooldown = .75;
        }
        if (grounded && x > 27.5 && x < 28.4 && !jumped.contains('fence')) {
          jump('fence');
        }
        // Push the cart to the wall, get up on it, then up the wall.
        final double cartRight =
            home.cart.body.position.x + home.cart.size.x / 2;
        if (grounded &&
            cartRight > 34.1 &&
            x < 33.7 &&
            feet > 6.9 &&
            !jumped.contains('cart')) {
          jump('cart');
        }
        if (grounded &&
            jumped.contains('cart') &&
            feet < 6.6 &&
            x > 33.3 &&
            !jumped.contains('wall')) {
          jump('wall');
        }
        if (mode == InteractionMode.hanging ||
            mode == InteractionMode.climbing) {
          climbedWall |= x > 33 && x < 37;
        }
        if (grounded && x > 46.1 && x < 46.6 && !jumped.contains('plank')) {
          jump('plank');
        }
        if (grounded && x > 47 && x < 51.2) rodePlank = true;
        if (grounded &&
            x > 50.4 &&
            x < 51.2 &&
            feet > 7.0 &&
            !jumped.contains('lip')) {
          jump('lip');
        }
        if (grounded && x > 57.2 && x < 58 && !jumped.contains('log')) {
          jump('log');
        }
        if (grounded && x > 65.3 && x < 66 && !jumped.contains('gully')) {
          jump('gully');
        }
        if (mode == InteractionMode.swinging) {
          swung = true;
          final double vx = player.velocity.x;
          // Let go at the far end of a swing; if it falls short and
          // the rope is caught again, the next swing.
          if (x > 68.4 && vx > 1.5 && releaseCooldown <= 0) {
            releaseCooldown = 2.0;
            jump('release');
          }
        }
        if (grounded && x > 82.3 && x < 83 && !jumped.contains('rock')) {
          jump('rock');
        }
        if (grounded && x > 92.1 && x < 92.8 && !jumped.contains('log2')) {
          jump('log2');
        }
      }
      driveExtension(game);
      game.update(1 / 60);
      expect(
        player.isDead,
        isFalse,
        reason:
            'died at x=${x.toStringAsFixed(2)} after $jumped '
            '(mode $mode, plank ${home.plank.body.angle.toStringAsFixed(2)})',
      );
      if (x > reached) reached = x;
    }
    intent.setKeyboardState(axis: 0);
    expect(
      home.isComplete,
      isTrue,
      reason:
          'stopped at x=${player.body.position.x.toStringAsFixed(2)} '
          '(furthest ${reached.toStringAsFixed(1)}) after $jumped; '
          'y ${player.body.position.y.toStringAsFixed(2)} mode '
          '${player.interactions.mode.name} state ${player.state.name}',
    );
    expect(climbedWall, isTrue, reason: 'the wall is climbed from the cart');
    expect(rodePlank, isTrue, reason: 'the ditch is crossed on the plank');
    expect(swung, isTrue, reason: 'the gully is crossed on the tyre swing');
    expect(game.checkpoints.activeCheckpoint.x, greaterThan(99));
  });

  testWidgets('without the cart the wall cannot be climbed', (tester) async {
    final game = await boot(tester);
    step(game, 3);
    final home = game.stage! as HomeChapter;
    game.director!.begin();
    for (var i = 0; i < 60 * 20 && game.intent.isScripted; i++) {
      driveExtension(game);
      game.update(1 / 60);
    }
    // Put him on the far side of the cart, at the foot of the wall.
    home.player.teleportTo(Vector2(33.6, home.groundAt(33.6) - 0.65));
    step(game, 0.5);
    for (var k = 0; k < 4; k++) {
      game.intent.setKeyboardState(axis: 1);
      game.intent.requestJump();
      step(game, 1.4);
    }
    game.intent.setKeyboardState(axis: 0);
    expect(home.player.body.position.x, lessThan(34.3));
  });
}
