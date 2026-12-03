// The main menu at 1920x1080 for store pages:
//   flutter test tool/capture/capture_store_menu_test.dart
// Frame goes to build/store/raw/menu.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/ui/title_screen.dart';

import '../../test/support/campaign.dart';
import 'capture_chapters_test.dart' show loadFonts;

void main() {
  testWidgets('store menu', (tester) async {
    tester.view.physicalSize = const ui.Size(1920, 1080);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.runAsync(loadFonts);
    final game = await bootCampaign(tester);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(key: key, child: TitleScreen(game: game)),
      ),
    );
    for (var i = 0; i < 45; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    Directory('build/store/raw').createSync(recursive: true);
    File('build/store/raw/menu.png').writeAsBytesSync(bytes!);
  });
}
