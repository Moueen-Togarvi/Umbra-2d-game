import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/journey_chapter.dart';
import 'package:umbra/chapters/puzzle_route.dart';
import 'support/campaign.dart';
import 'support/route_pilot.dart';

void main() {
  testWidgets('raft can be boarded and crossed after checkpoint restore', (
    tester,
  ) async {
    final game = await bootCampaign(tester);
    // The Floodworks (chapter 14) crosses its pool on a raft.
    final chapter = await enterChapter<JourneyChapter>(tester, game, 13);
    final room = chapter.rooms.firstWhere((r) => r.kind == PuzzleKind.raft);
    final xs = chapter.checkpointXs;
    var before = 0;
    for (var i = 0; i < xs.length; i++) {
      if (xs[i] <= room.x + 1) before = i;
    }
    chapter.resumeAt('checkpoint-$before');
    await stepUntil(
      tester,
      game,
      () => (chapter.checkpoints.activeCheckpoint.x - xs[before]).abs() < .5,
    );
    final pilot = RoutePilot(game);
    for (var i = 0;
        i < 60 * 90 && chapter.player.body.position.x < room.end;
        i++) {
      pilot.tick();
      game.update(1 / 60);
      if (chapter.player.isDead) break;
    }
    expect(chapter.player.isDead, isFalse);
    expect(chapter.player.body.position.x, greaterThanOrEqualTo(room.end));
  });
}
