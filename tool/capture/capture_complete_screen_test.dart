// The chapter-complete screen at phone size, for checking its look:
//   flutter test tool/capture/capture_complete_screen_test.dart
// Frame goes to build/chapters-preview/complete/screen.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/chapters/chapter.dart';
import 'package:umbra/ui/chapter_complete_screen.dart';

import '../../test/support/campaign.dart';
import 'capture_chapters_test.dart' show loadFonts;

void main() {
  testWidgets('complete screen', (tester) async {
    tester.view.physicalSize = const ui.Size(1600, 720);
    tester.view.devicePixelRatio = 2;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.runAsync(loadFonts);
    final game = await bootCampaign(tester, completionOverlay: true);
    await enterChapter<Chapter>(tester, game, 0);
    final director = game.director!;
    director.chapter!.complete();
    game.update(1 / 60);
    await tester.pump();
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: key,
          child: ChapterCompleteScreen(game: game),
        ),
      ),
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    Directory('build/chapters-preview/complete').createSync(recursive: true);
    File('build/chapters-preview/complete/screen.png')
        .writeAsBytesSync(bytes!);
  });
}
