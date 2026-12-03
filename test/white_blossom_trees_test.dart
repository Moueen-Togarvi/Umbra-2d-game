import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/render/white_blossom_tree.dart';

void main() {
  testWidgets('outdoor chapters keep blossom trees on clear, solid ground', (
    tester,
  ) async {
    final game = UmbraGame(campaign: true);
    await tester.pumpWidget(GameWidget(game: game));
    for (var i = 0; i < 80 && game.stage?.isLoaded != true; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 35)),
      );
      await tester.pump();
    }
    for (var i = 0; i < 180; i++) {
      game.update(1 / 60);
    }
    game.pauseEngine();
    addTearDown(() {
      game.pauseEngine();
      if (game.world.physicsWorld.isValid) game.world.physicsWorld.destroy();
    });

    for (var chapterIndex = 0; chapterIndex < 15; chapterIndex++) {
      if (chapterIndex > 0) {
        game.director!.playChapter(chapterIndex);
        for (var frame = 0; frame < 900; frame++) {
          game.update(1 / 60);
          if (game.director!.isPlaying &&
              !game.director!.isBusy &&
              game.stage?.isLoaded == true) {
            break;
          }
          if (frame % 4 == 0) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 2)),
            );
            await tester.pump();
          }
        }
      }

      final chapter = game.stage! as Chapter;
      final trees = chapter.children.whereType<WhiteBlossomTree>().toList();
      // One landmark tree, outdoors, in the few chapters that keep it;
      // caves, castle rooms and the other outdoor chapters have none.
      expect(
        trees.length,
        chapter.grassy && Chapter.blossomChapters.contains(chapter.number)
            ? 1
            : 0,
        reason: 'chapter ${chapter.number} matches its environment',
      );
      trees.sort((a, b) => a.position.x.compareTo(b.position.x));
      for (var i = 1; i < trees.length; i++) {
        expect(
          trees[i].position.x - trees[i - 1].position.x,
          greaterThan(trees[i].size.x * .5),
          reason: 'chapter ${chapter.number}: each tree stands apart',
        );
      }
      for (final tree in trees) {
        final double x = tree.position.x;
        expect(
          chapter.terrain.segmentAt(x),
          isNotNull,
          reason: 'chapter ${chapter.number}: tree cannot stand over a pit',
        );
        // The foot is sunk a little into the ground: never a gap under it.
        expect(tree.position.y, greaterThanOrEqualTo(chapter.groundAt(x)));
        expect(tree.position.y, lessThan(chapter.groundAt(x) + .5));
      }
    }
  });
}
