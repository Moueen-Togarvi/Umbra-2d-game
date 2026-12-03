// The boy close up standing still after a walk, with numbers for what
// looks wrong while he stands:
//   flutter test tool/capture/capture_stand_test.dart
// Frames go to build/chapters-preview/stand/; printed: steps taken in
// place, how far the feet are apart, how fast a planted foot slid and the
// worst knee/ankle jolt, while standing.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/character/character_rig.dart';
import 'package:umbra/config/game_config.dart';
import 'package:umbra/entities/player.dart';
import 'package:umbra/game/umbra_game.dart';

void main() {
  testWidgets('stand', (tester) async {
    const size = Size(1600, 720);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final game = UmbraGame();
    await tester.pumpWidget(GameWidget(game: game));
    for (
      var i = 0;
      i < 40 && game.world.descendants().whereType<Player>().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    game.pauseEngine();
    addTearDown(game.pauseEngine);
    final player = game.world.descendants().whereType<Player>().single;
    const double h = GameConfig.playerHeight;

    // What is measured as it goes.
    var below = 0.0, slide = 0.0, jolt = 0.0;
    var phase = 'start';
    final worst = <String, List<double>>{};
    void note(int i, double v) {
      final w = worst.putIfAbsent(phase, () => [0, 0, 0]);
      w[i] = math.max(w[i], v);
    }

    var worstTop = double.infinity;
    final last = <RigJoint, List<Vector2>>{};
    final lastAnkle = <RigJoint, Vector2>{};
    void measure() {
      final pose = player.rigPoseWorld;
      final double ground = player.body.position.y + h / 2;
      for (final j in const [
        RigJoint.frontKnee,
        RigJoint.backKnee,
        RigJoint.frontAnkle,
        RigJoint.backAnkle,
      ]) {
        below = math.max(below, pose[j].y - ground);
        note(0, pose[j].y - ground);
        final hip =
            pose[j == RigJoint.frontKnee || j == RigJoint.frontAnkle
                ? RigJoint.frontHip
                : RigJoint.backHip];
        final rel = pose[j] - hip;
        final seen = last.putIfAbsent(j, () => []);
        seen.add(rel);
        if (seen.length > 3) seen.removeAt(0);
        if (seen.length == 3) {
          jolt = math.max(jolt, (seen[2] - seen[1] * 2 + seen[0]).length);
          note(2, (seen[2] - seen[1] * 2 + seen[0]).length);
        }
      }
      // A foot at the ground should stay put while it is down.
      if (player.isOnGround) {
        for (final j in const [RigJoint.frontAnkle, RigJoint.backAnkle]) {
          final now = pose[j];
          final was = lastAnkle[j];
          if (was != null &&
              (now.y - ground).abs() < 0.045 &&
              (was.y - ground).abs() < 0.045) {
            slide = math.max(slide, (now.x - was.x).abs() * 120);
            note(1, (now.x - was.x).abs() * 120);
          }
          lastAnkle[j] = now.clone();
        }
      }
      if (player.isLow) {
        final double top = pose[RigJoint.head].y - CharacterRig.headRadius * h;
        worstTop = math.min(
          worstTop,
          top - (ground - h * GameConfig.lowHeightRatio),
        );
      }
    }

    void step(double seconds, [String? what]) {
      if (what != null) phase = what;
      for (var i = 0; i < (seconds * 120).round(); i++) {
        game.update(1 / 120);
        measure();
      }
    }

    var n = 0;
    final dir = Directory('build/chapters-preview/stand')
      ..createSync(recursive: true);
    Future<void> shot(String what) async {
      // Close on the boy.
      final view = game.camera.viewfinder;
      final keepSize = view.visibleGameSize?.clone();
      final keepAt = view.position.clone();
      view.visibleGameSize = Vector2(4.4, 1.98);
      view.position = player.body.position + Vector2(0, -0.2);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawColor(const ui.Color(0xFFEDEBE6), ui.BlendMode.src);
      game.render(canvas);
      final picture = recorder.endRecording();
      if (keepSize != null) view.visibleGameSize = keepSize;
      view.position = keepAt;
      final bytes = await tester.runAsync(() async {
        final image = await picture.toImage(
          size.width.toInt(),
          size.height.toInt(),
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        return data!.buffer.asUint8List();
      });
      picture.dispose();
      File(
        '${dir.path}/${(n++).toString().padLeft(2, '0')}_$what.png',
      ).writeAsBytesSync(bytes!);
    }

    final intent = game.intent;
    var steps = 0;
    var wasStepping = false;
    var spread = 0.0;
    void standStill(double seconds) {
      phase = 'standing';
      for (var i = 0; i < (seconds * 120).round(); i++) {
        game.update(1 / 120);
        measure();
        final now = player.isSteppingInPlace;
        if (now && !wasStepping) steps++;
        wasStepping = now;
        final t = player.rigFootTargets;
        spread = (t[0].x - t[1].x).abs();
      }
    }

    player.teleportTo(Vector2(19, 5));
    step(1.0, 'settle');
    intent.setKeyboardState(axis: 1);
    step(1.2, 'walk');
    await shot('walking');
    intent.setKeyboardState(axis: 0);
    step(0.6, 'stopping');
    await shot('stopped');
    // Only the standing counts.
    below = 0;
    slide = 0;
    jolt = 0;
    worst.clear();
    last.clear();
    lastAnkle.clear();
    standStill(1.5);
    await shot('standing_2s');
    standStill(3.5);
    await shot('standing_5s');
    final w = worst['standing'] ?? [0, 0, 0];
    // ignore: avoid_print
    print(
      'STAND steps $steps  feet apart ${(spread * 100).toStringAsFixed(1)} cm'
      '  slide ${(w[1] * 100).toStringAsFixed(1)} cm/s'
      '  jolt ${(w[2] * 1000).toStringAsFixed(1)} mm',
    );
    // ignore: avoid_print
    print('WORSTTOP $worstTop');
  });
}
