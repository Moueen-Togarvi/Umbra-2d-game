import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/world/footprint.dart';
import 'support/campaign.dart';

void main() {
  for (final index in [1, 2, 8, 16, 26]) {
    testWidgets('chapter ${index + 1} ambushes stand on clear ground', (
      tester,
    ) async {
      final game = await bootCampaign(tester);
      final chapter = await enterChapter<Chapter>(tester, game, index);
      for (var i = 0; i < 40; i++) {
        game.update(1 / 60);
      }
      final ambushes = [
        for (final room in chapter.puzzleRooms)
          if (room.ambush) room,
      ];
      // ignore: avoid_print
      print('chapter ${index + 1}: ${ambushes.length} ambushes '
          'in ${chapter.puzzleRooms.length} rooms');
      expect(ambushes, isNotEmpty);
      for (final room in ambushes) {
        final hunter = room.hunter!;
        expect(hunter.vampire.killable, isTrue);
        expect(hunter.left, greaterThanOrEqualTo(room.x));
        expect(hunter.right, lessThanOrEqualTo(room.end));
        for (final thing in chapter.descendants().whereType<HasFootprint>()) {
          final box = thing.footprint;
          expect(
            box.right <= hunter.left || box.left >= hunter.right,
            isTrue,
            reason: '${room.kind} ambush overlaps $thing',
          );
        }
      }
    });
  }
}
