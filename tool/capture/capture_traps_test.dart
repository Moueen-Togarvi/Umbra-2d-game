// Every kind of trap in the campaign, close up at phone size, to check that
// each one reads clearly (a dark body, red on its points):
//   flutter test tool/capture/capture_traps_test.dart
// Frames go to build/chapters-preview/traps/<kind>_ch<n>.png, up to two
// chapters per kind.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/entities/castle_props.dart';
import 'package:umbra/entities/castle_traps.dart';
import 'package:umbra/entities/clock_props.dart';
import 'package:umbra/entities/deep_props.dart';
import 'package:umbra/entities/hazard.dart';
import 'package:umbra/entities/outdoor_props.dart';
import 'package:umbra/entities/trap_props.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/world/footprint.dart';

import '../../test/support/campaign.dart';
import 'capture_chapters_test.dart' show loadFonts;

final Directory out = Directory('build/chapters-preview/traps');

/// The trap kinds, and where one stands (x, ground y) or null.
Vector2? _where(Component c) => switch (c) {
  final Hazard h when h.isLoaded => h.body.position.clone(),
  final Portcullis p when p.isLoaded => p.body.position.clone(),
  final StrikingHammer h => h.axle.clone(),
  final RockFall r => r.from.clone(),
  final HasFootprint f
      when f is BearTrap ||
          f is StakeRow ||
          f is StalactiteRow ||
          f is TimedHazardRow ||
          f is ArrowTrap ||
          f is Collapse =>
    Vector2(f.footprint.center.dx, f.footprint.bottom),
  _ => null,
};

void main() {
  testWidgets('every trap kind', (tester) async {
    tester.view.physicalSize = const ui.Size(1600, 720);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.runAsync(loadFonts);
    final game = await bootCampaign(tester);
    final seen = <String, int>{};
    for (var index = 0; index < 40; index++) {
      final chapter = await enterChapter<Chapter>(tester, game, index);
      game.intent.noteKeyboard();
      for (var i = 0; i < 40; i++) {
        game.update(1 / 60);
      }
      final found = <String, Vector2>{};
      for (final c in chapter.descendants()) {
        final at = _where(c);
        if (at == null) continue;
        final kind = c.runtimeType.toString();
        if ((seen[kind] ?? 0) >= 2 || found.containsKey(kind)) continue;
        found[kind] = at;
      }
      for (final MapEntry(key: kind, value: at) in found.entries) {
        seen[kind] = (seen[kind] ?? 0) + 1;
        final x = at.x - 2.6;
        chapter.player.teleportTo(Vector2(x, chapter.groundAt(x) - .65));
        for (var s = 0; s < 4; s++) {
          for (var f = 0; f < 15; f++) {
            game.update(1 / 60);
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        await _shot(tester, game, '${kind}_ch${index + 1}');
      }
    }
    // ignore: avoid_print
    print('TRAPS $seen');
  });
}

Future<void> _shot(WidgetTester tester, UmbraGame game, String name) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawColor(game.backgroundColor(), ui.BlendMode.src)
    ..scale(2);
  game.render(canvas);
  final picture = recorder.endRecording();
  final bytes = await tester.runAsync(() async {
    final image = await picture.toImage(1600, 720);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  });
  out.createSync(recursive: true);
  File('${out.path}/$name.png').writeAsBytesSync(bytes!);
}

