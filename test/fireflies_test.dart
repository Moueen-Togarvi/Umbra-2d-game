import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:umbra/chapters/campaign_catalog.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/entities/firefly.dart';
import 'package:umbra/story/progress_store.dart';
import 'support/campaign.dart';

void main() {
  testWidgets('every chapter lays out five fireflies on reachable ground', (
    tester,
  ) async {
    final game = await bootCampaign(tester);
    for (var index = 0; index < 40; index++) {
      final chapter = await enterChapter<Chapter>(tester, game, index);
      for (var i = 0; i < 40; i++) {
        game.update(1 / 60);
      }
      final flies = chapter.descendants().whereType<Firefly>().toList();
      expect(flies, hasLength(Chapter.fireflyCount), reason: 'ch ${index + 1}');
      for (final fly in flies) {
        final above = chapter.groundAt(fly.position.x) - fly.position.y;
        // Standing, or at the top of a jump, his middle comes within reach.
        expect(above, inInclusiveRange(.8, 1.7), reason: 'ch ${index + 1}');
      }
    }
  });

  testWidgets('every firefly in chapter 1 is taken by walking and jumping', (
    tester,
  ) async {
    final game = await bootCampaign(tester);
    final chapter = await enterChapter<Chapter>(tester, game, 0);
    for (var i = 0; i < 60; i++) {
      game.update(1 / 60);
    }
    final flies = chapter.descendants().whereType<Firefly>().toList();
    expect(flies, hasLength(Chapter.fireflyCount));
    for (final fly in flies) {
      final x = fly.position.x;
      final high = chapter.groundAt(x) - fly.position.y > 1.2;
      chapter.player.teleportTo(
        Vector2(x - 2.2, chapter.groundAt(x - 2.2) - .65),
      );
      // A story moment on the way (looking back at home) holds him first.
      for (var i = 0; i < 60 * 8; i++) {
        game.update(1 / 60);
        if (i > 20 && !game.intent.isScripted) break;
      }
      game.intent.setKeyboardState(axis: 1);
      var jumped = false;
      var lastX = chapter.player.body.position.x;
      var still = 0;
      for (var i = 0; i < 180 && !fly.taken; i++) {
        final bx = chapter.player.body.position.x;
        final gap = fly.position.x - bx;
        if (high && !jumped && gap < 1.1) {
          game.intent.requestJump();
          jumped = true;
        }
        // Stopped by something low (a fence, a log): over it, as a player
        // would.
        still = (bx - lastX).abs() < .005 ? still + 1 : 0;
        lastX = bx;
        if (still == 8 && chapter.player.isOnGround) game.intent.requestJump();
        game.update(1 / 60);
      }
      game.intent.setKeyboardState(axis: 0);
      expect(
        fly.taken,
        isTrue,
        reason: 'firefly ${fly.index} at x=${x.toStringAsFixed(1)} '
            '(${high ? 'high' : 'low'})',
      );
    }
  });

  testWidgets('a firefly taken counts towards the run and is not put back', (
    tester,
  ) async {
    final game = await bootCampaign(tester);
    final chapter = await enterChapter<Chapter>(tester, game, 2);
    for (var i = 0; i < 40; i++) {
      game.update(1 / 60);
    }
    final fly = chapter.descendants().whereType<Firefly>().first;
    chapter.player.teleportTo(fly.position + Vector2(0, .3));
    for (var i = 0; i < 10; i++) {
      game.update(1 / 60);
    }
    expect(chapter.fireflyCollected, contains(fly.index));
    expect(game.progress.runFireflies, contains(fly.index));
  });

  test('stars keep the best and a run survives reloading', () async {
    SharedPreferences.setMockInitialValues({});
    final progress = await ProgressStore.load();
    await progress.enter(3);
    progress
      ..runFireflies.addAll([0, 2])
      ..runDeaths = 4
      ..runSeconds = 95;
    await progress.saveCheckpoint(CampaignCatalog.ids[3], 'a');
    await progress.recordStars(3, 2);
    await progress.recordStars(3, 1);
    final loaded = await ProgressStore.load();
    expect(loaded.starsFor(3), 2);
    expect(loaded.runFireflies, {0, 2});
    expect(loaded.runDeaths, 4);
    expect(loaded.runSeconds, 95);
  });
}
