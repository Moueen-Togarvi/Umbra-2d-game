import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/palette.dart';
import 'main_menu_choice.dart';
import 'menu_frame_painter.dart';

/// What each key does on a keyboard, in the game's own type. Shown from the
/// title and the pause menu, so anyone at a PC can find a key without a
/// tutorial. Touch players get the same help from the button icons.
class ControlsScreen extends StatelessWidget {
  const ControlsScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  /// Each key (or pair of keys) and what it does. Public so the tests can
  /// check that every key the game reads is listed here.
  static const List<(String, String)> keys = [
    ('A  D   ·   LEFT  RIGHT', 'Walk left and right'),
    ('SPACE   W   ·   UP', 'Jump. On a rope, climb up'),
    (
      'S   ·   DOWN',
      'Crouch while walking; hold still to sit. On a rope, climb down',
    ),
    ('E   ·   CTRL', 'Take hold of a crate or a rope. Hold and pull it'),
    ('J   ·   F', 'Slash with the sword'),
    ('K', 'Throw a star'),
    ('L   ·   SHIFT', 'Dash forward'),
    ('ESC', 'Pause'),
    ('R', 'Start again from the last checkpoint'),
    ('M', 'Sound on or off'),
  ];

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final unit = size.shortestSide / 100;
    final width = math.min(size.width * .82, 560.0);
    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          onBack();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
              child: const ColoredBox(color: Color(0x66080A0B)),
            ),
            const CustomPaint(painter: MenuFramePainter()),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(vertical: unit * 3),
                  child: SizedBox(
                    width: width,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'CONTROLS',
                          style: TextStyle(
                            fontFamily: 'Cinzel',
                            fontSize: (unit * 5).clamp(24, 44),
                            letterSpacing: (unit * 1.4).clamp(5, 12),
                            color: Palette.brandInk,
                          ),
                        ),
                        SizedBox(height: unit * 2.4),
                        for (final (keyLabel, what) in keys)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: unit * .45),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: width * .38,
                                  child: Text(
                                    keyLabel,
                                    textAlign: TextAlign.right,
                                    style: TextStyle(
                                      fontFamily: 'Cinzel',
                                      fontSize: (unit * 2.2).clamp(12, 18),
                                      letterSpacing: 1.5,
                                      color: Palette.lampAmber,
                                    ),
                                  ),
                                ),
                                SizedBox(width: width * .05),
                                Expanded(
                                  child: Text(
                                    what,
                                    style: TextStyle(
                                      fontFamily: 'Cormorant',
                                      fontStyle: FontStyle.italic,
                                      fontSize: (unit * 2.6).clamp(14, 20),
                                      color: Palette.brandInk.withValues(
                                        alpha: .9,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        SizedBox(height: unit * 2),
                        MainMenuChoice(
                          label: 'Back',
                          unit: unit,
                          selected: true,
                          centered: true,
                          ornamental: true,
                          minimumWidth: math.min(size.width * .52, 300),
                          autofocus: false,
                          onHighlight: () {},
                          onTap: onBack,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
