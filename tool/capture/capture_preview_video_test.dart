// Frames for the CrazyGames hover preview video: 1920x1080 at 30 fps, no
// touch buttons, the boy driven through real rooms by the control-only
// route pilot (test/support/route_pilot.dart).
//   flutter test tool/capture/capture_preview_video_test.dart
// Frames go to build/preview/<clip>/0000.png ...; tool/capture/
// make_preview_video.sh turns them into the landscape and portrait videos.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/journey_chapter.dart';
import 'package:umbra/chapters/puzzle_route.dart';
import 'package:umbra/game/umbra_game.dart';

import '../../test/support/campaign.dart';
import '../../test/support/route_pilot.dart';
import 'capture_chapters_test.dart' show loadFonts;

final Directory out = Directory('build/preview');

/// (clip name, chapter number from 1, room kind, metres before the room's
/// first thing to start, seconds to settle unrecorded, seconds to record).
const clips = <(String, int, PuzzleKind, double, double, double)>[
  ('a_rope', 2, PuzzleKind.rope, 7, .3, 4.5),
  ('b_zipline', 3, PuzzleKind.zipline, 4, 1, 4.5),
  ('c_chase', 4, PuzzleKind.chase, 3, 1, 4.5),
  ('d_drawbridge', 7, PuzzleKind.drawbridge, 4, 1, 4.5),
  ('e_collapse', 10, PuzzleKind.collapse, 4, 1, 4.5),
];

const int fps = 30;

void main() {
  final only = Platform.environment['UMBRA_CLIP'];
  for (final (name, number, kind, before, settle, seconds) in clips) {
    if (only != null && only != name) continue;
    testWidgets('preview clip $name', (tester) async {
      tester.view.physicalSize = const ui.Size(1920, 1080);
      tester.view.devicePixelRatio = 1.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.runAsync(loadFonts);
      final game = await bootCampaign(tester);
      final chapter = await enterChapter<JourneyChapter>(
        tester,
        game,
        number - 1,
      );
      // No buttons at all: CrazyGames preview videos carry no UI.
      game.desktopDevice = true;
      game.hideHud = true;
      game.intent.noteKeyboard();
      final room = chapter.rooms.firstWhere((r) => r.kind == kind);
      var at = room.start + 4;
      final first = (room.gap?.$1 ?? room.x + 12) - before;
      if (first > at) at = first;
      chapter.player.teleportTo(Vector2(at, chapter.groundAt(at) - .65));
      final pilot = RoutePilot(game);
      void step() {
        if (!game.intent.isScripted) pilot.tick();
        game.update(1 / 60);
      }

      // Let the camera arrive and the world settle before recording.
      for (var f = 0; f < settle * 60; f++) {
        step();
        if (f % 30 == 0) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
      }
      final dir = Directory('${out.path}/$name')..createSync(recursive: true);
      for (final f in dir.listSync()) {
        f.deleteSync();
      }
      final perFrame = 60 ~/ fps;
      for (var frame = 0; frame < seconds * fps; frame++) {
        for (var s = 0; s < perFrame; s++) {
          step();
        }
        await _frame(tester, game, '${dir.path}/${_pad(frame)}.png');
      }
    }, timeout: const Timeout(Duration(minutes: 20)));
  }
}

String _pad(int n) => n.toString().padLeft(4, '0');

Future<void> _frame(WidgetTester tester, UmbraGame game, String path) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(game.backgroundColor(), ui.BlendMode.src)
    ..scale(1.5);
  game.render(canvas);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(1920, 1080);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  picture.dispose();
  File(path).writeAsBytesSync(bytes!);
}
