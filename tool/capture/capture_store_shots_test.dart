// Clean gameplay frames for store pages (itch.io, CrazyGames, Playables):
// 1920x1080, no touch buttons, no hints.
//   flutter test tool/capture/capture_store_shots_test.dart
// Frames go to build/store/raw/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/chapters/puzzle_route.dart';
import 'package:umbra/game/umbra_game.dart';

import '../../test/support/campaign.dart';
import 'capture_chapters_test.dart' show loadFonts;

final Directory out = Directory('build/store/raw');

/// (chapter index, a puzzle kind to stand before or null, x if no kind,
/// metres before the room's first thing).
const shots = <(int, PuzzleKind?, double, double)>[
  (0, null, 11, 0),
  (0, null, 30, 0),
  (1, null, 2.5, 0),
  (1, PuzzleKind.rope, 0, 4),
  (2, PuzzleKind.zipline, 0, 3),
  (2, PuzzleKind.logBridge, 0, 4),
  (4, PuzzleKind.bridge, 0, 4),
  (5, PuzzleKind.cages, 0, 3),
  (7, PuzzleKind.raft, 0, 4),
  (9, PuzzleKind.rockfall, 0, 2),
  (12, PuzzleKind.boulder, 0, 3),
  (19, PuzzleKind.chandelier, 0, 4),
  (19, PuzzleKind.pendulum, 0, 4),
  (24, PuzzleKind.cages, 0, 3),
  (29, PuzzleKind.floodRise, 0, 3),
  (32, PuzzleKind.drawbridge, 0, 4),
  (34, PuzzleKind.collapse, 0, 3),
  (37, PuzzleKind.traps, 0, 3),
];

void main() {
  for (final (i, (index, kind, x, before)) in shots.indexed) {
    testWidgets('store shot $i', (tester) async {
      tester.view.physicalSize = const ui.Size(1920, 1080);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.runAsync(loadFonts);
      final game = await bootCampaign(tester);
      final chapter = await enterChapter<Chapter>(tester, game, index);
      // As a keyboard player sees it: no touch buttons.
      game.intent.noteKeyboard();
      var at = x;
      if (kind != null) {
        final rooms = chapter.puzzleRooms.where((r) => r.kind == kind);
        if (rooms.isEmpty) return;
        final room = rooms.first;
        at = room.start + 4;
        final first = (room.gap?.$1 ?? room.x + 12) - before;
        if (first > at) at = first;
      }
      chapter.player.teleportTo(Vector2(at, chapter.groundAt(at) - .65));
      for (var s = 0; s < 6; s++) {
        for (var f = 0; f < 20; f++) {
          game.update(1 / 60);
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
      }
      await _shot(tester, game, 'ch${index + 1}_${kind?.name ?? 'x${x.round()}'}');
    });
  }
}

Future<void> _shot(WidgetTester tester, UmbraGame game, String name) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(game.backgroundColor(), ui.BlendMode.src)
    ..scale(1.5);
  game.render(canvas);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(1920, 1080);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  out.createSync(recursive: true);
  File('${out.path}/$name.png').writeAsBytesSync(bytes!);
}
