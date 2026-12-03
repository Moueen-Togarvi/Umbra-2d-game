// Frames as a phone shows them: an 800 × 360 point screen at twice the
// pixels, with the real fonts, for checking the controls, the hints and the
// look of a place.
//   flutter test tool/capture/capture_phone_test.dart
// Frames go to build/chapters-preview/phone/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flame/components.dart' show Vector2;
import 'package:flame/game.dart' show GameWidget;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/chapters/journey_chapter.dart';
import 'package:umbra/chapters/puzzle_route.dart';
import 'package:umbra/entities/firefly.dart';
import 'package:umbra/game/umbra_game.dart';
import 'package:umbra/story/chapter_director.dart';
import 'package:umbra/story/night_bat.dart';
import 'package:umbra/ui/chapter_complete_screen.dart';

import '../../test/support/campaign.dart';
import 'capture_chapters_test.dart' show loadFonts;

final Directory out = Directory('build/chapters-preview/phone');

void main() {
  void view(WidgetTester tester) {
    tester.view.physicalSize = const Size(1600, 720);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> shot(WidgetTester tester, UmbraGame game, String name) async {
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

  void step(UmbraGame game, int frames) {
    for (var i = 0; i < frames; i++) {
      game.update(1 / 60);
    }
  }

  Future<void> settle(WidgetTester tester, UmbraGame game) async {
    for (var i = 0; i < 6; i++) {
      step(game, 10);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
  }

  Future<void> walkTo(
    WidgetTester tester,
    UmbraGame game,
    Chapter chapter,
    double x,
  ) async {
    chapter.player.teleportTo(Vector2(x, chapter.groundAt(x) - .65));
    await settle(tester, game);
  }

  testWidgets('Home, start to the ditch', (tester) async {
    view(tester);
    await tester.runAsync(loadFonts);
    final game = await bootCampaign(tester);
    final home = await enterChapter<Chapter>(tester, game, 0);
    for (final x in [12.0, 16.0, 20.0, 24.0, 28.0, 33.0, 38.0, 43.0, 48.0]) {
      await walkTo(tester, game, home, x);
      await shot(tester, game, 'home_${x.round()}');
    }
    // With the sword and stars in hand: every button showing.
    game.kit
      ..hasSword = true
      ..hasShuriken = true
      ..refill();
    await walkTo(tester, game, home, 64);
    await shot(tester, game, 'home_64_buttons');
    game.intent.requestDash();
    step(game, 2);
    await shot(tester, game, 'buttons_dash_cooldown');
  });

  testWidgets('Chapter 2: stakes, a bat, fireflies, an ambush', (tester) async {
    view(tester);
    await tester.runAsync(loadFonts);
    final game = await bootCampaign(tester);
    final chapter = await enterChapter<JourneyChapter>(tester, game, 1);
    final room = chapter.rooms.firstWhere((r) => r.kind == PuzzleKind.spikes);
    await walkTo(tester, game, chapter, room.x + 23.6);
    game.intent.setKeyboardState(axis: -1);
    step(game, 4);
    game.intent.setKeyboardState(axis: 0);
    await settle(tester, game);
    await shot(tester, game, 'ch2_stakes');

    final fly = chapter.descendants().whereType<Firefly>().first;
    await walkTo(tester, game, chapter, fly.position.x - 2.2);
    await shot(tester, game, 'ch2_firefly');

    final ambush = chapter.rooms.firstWhere((r) => r.ambush);
    final v = ambush.hunter!.vampire;
    await walkTo(tester, game, chapter, ambush.hunter!.left - 3);
    ambush.hunter!.reset(ambush.hunterStart!);
    step(game, 1);
    await shot(tester, game, 'ch2_ambush_${v.x.round()}');

    final bat = chapter.descendants().whereType<NightBat>().first;
    final bx = bat.perch.x - 7;
    chapter.player.teleportTo(Vector2(bx, chapter.groundAt(bx) - .65));
    await settle(tester, game);
    bat.reset();
    await shot(tester, game, 'bat_0_hang');
    chapter.player.teleportTo(Vector2(bx + 2.6, chapter.groundAt(bx) - .65));
    for (var i = 1; i <= 6; i++) {
      step(game, 6);
      await shot(tester, game, 'bat_$i');
    }
  });

  testWidgets('chapter results', (tester) async {
    view(tester);
    await tester.runAsync(loadFonts);
    final key = GlobalKey();
    final game = UmbraGame(campaign: true);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: GameWidget<UmbraGame>(
            game: game,
            overlayBuilderMap: {
              ChapterDirector.completeOverlay: (context, game) =>
                  ChapterCompleteScreen(game: game),
            },
          ),
        ),
      ),
    );
    for (var i = 0; i < 60 && game.stage?.isLoaded != true; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    game.pauseEngine();
    final chapter = await enterChapter<Chapter>(tester, game, 2);
    game.progress
      ..runFireflies.addAll([0, 1, 3, 4])
      ..runDeaths = 5
      ..runSeconds = 312;
    chapter.complete();
    game.update(1 / 60);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    out.createSync(recursive: true);
    File('${out.path}/results.png').writeAsBytesSync(bytes!);
    game.pauseEngine();
    if (game.world.physicsWorld.isValid) game.world.physicsWorld.destroy();
  });
}
