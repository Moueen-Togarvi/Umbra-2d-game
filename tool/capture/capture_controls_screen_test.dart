// The Controls screen at PC size, for checking its look:
//   flutter test tool/capture/capture_controls_screen_test.dart
// Frame goes to build/chapters-preview/controls/screen.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbra/ui/controls_screen.dart';

import 'capture_chapters_test.dart' show loadFonts;

void main() {
  testWidgets('controls screen', (tester) async {
    tester.view.physicalSize = const ui.Size(1280, 720);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.runAsync(loadFonts);
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ColoredBox(
          color: const Color(0xFF111214),
          child: RepaintBoundary(
            key: key,
            child: ControlsScreen(onBack: () {}),
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    Directory('build/chapters-preview/controls').createSync(recursive: true);
    File('build/chapters-preview/controls/screen.png').writeAsBytesSync(bytes!);
  });
}
