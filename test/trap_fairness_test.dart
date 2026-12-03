import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/chapters/puzzle_route.dart';
import 'package:umbra/config/game_config.dart';
import 'package:umbra/entities/trap_props.dart';
import 'package:umbra/game/umbra_game.dart';

import 'support/campaign.dart';

/// The bear traps in the dark of the fireflies room (an itch.io player gave
/// up on them in chapter 5): they kill only what steps on them, never the boy beside one, and
/// a running jump clears one.
void main() {
  Future<(UmbraGame, Chapter, BearTrap)> setUp(WidgetTester tester) async {
    final game = await bootCampaign(tester);
    // Chapter 38 opens on the fireflies room (chapter 5's own copy went
    // with the story chapters' extension rooms).
    final chapter = await enterChapter<Chapter>(tester, game, 37);
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
    }
    final room = chapter.puzzleRooms.firstWhere(
      (r) => r.kind == PuzzleKind.fireflies,
    );
    // The second trap, with set ground either side.
    return (game, chapter, room.traps[1]);
  }

  void place(UmbraGame game, Chapter chapter, double x) {
    chapter.player.teleportTo(
      Vector2(x, chapter.groundAt(x) - GameConfig.playerHeight / 2),
    );
    for (var i = 0; i < 30; i++) {
      game.update(1 / 60);
    }
  }

  testWidgets('standing right beside a trap is safe', (tester) async {
    final (game, chapter, trap) = await setUp(tester);
    // His body's edge 12 cm short of the plate.
    final x = trap.x - BearTrap.triggerHalf - GameConfig.playerWidth / 2 - .12;
    place(game, chapter, x);
    for (var i = 0; i < 90; i++) {
      game.update(1 / 60);
    }
    expect(trap.sprung, isFalse);
    expect(chapter.player.isDead, isFalse);
  });

  testWidgets('a running jump clears a trap', (tester) async {
    final (game, chapter, trap) = await setUp(tester);
    place(game, chapter, trap.x - 2.6);
    game.intent.setKeyboardState(axis: 1);
    var jumped = false;
    for (var i = 0; i < 90; i++) {
      if (!jumped && chapter.player.body.position.x > trap.x - 1.05) {
        game.intent.requestJump();
        jumped = true;
      }
      game.update(1 / 60);
      if (chapter.player.body.position.x > trap.x + 1.4) break;
    }
    game.intent.setKeyboardState(axis: 0);
    expect(trap.sprung, isFalse);
    expect(chapter.player.isDead, isFalse);
  });

  testWidgets('walking onto a trap springs it', (tester) async {
    final (game, chapter, trap) = await setUp(tester);
    place(game, chapter, trap.x - 1.5);
    game.intent.setKeyboardState(axis: 1);
    for (var i = 0; i < 90 && !trap.sprung; i++) {
      game.update(1 / 60);
    }
    game.intent.setKeyboardState(axis: 0);
    expect(trap.sprung, isTrue);
    expect(chapter.player.isDead, isTrue);
  });
}
