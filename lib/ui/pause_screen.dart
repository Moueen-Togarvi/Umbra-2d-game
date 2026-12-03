import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/umbra_game.dart';
import 'main_menu_choice.dart';
import 'controls_screen.dart';
import 'menu_frame_painter.dart';
import 'menu_layout.dart';
import 'settings_panel.dart';
import 'control_layout_editor.dart';

/// Pause menu: the same frame, wordmark and ornamental choices as the main
/// menu, over the paused game.
class PauseScreen extends StatefulWidget {
  const PauseScreen({super.key, required this.game});
  final UmbraGame game;

  @override
  State<PauseScreen> createState() => _PauseScreenState();
}

class _PauseScreenState extends State<PauseScreen> {
  bool _leaving = false;
  bool _showSettings = false;
  bool _showControls = false;

  int _selection = 0;

  void _back() {
    if (_showControls) {
      setState(() => _showControls = false);
    } else if (_showSettings) {
      setState(() => _showSettings = false);
    } else {
      widget.game.resumeGameplay();
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final size = MediaQuery.sizeOf(context);
    final unit = size.shortestSide / 100;

    final actions = <(String, VoidCallback?)>[
      ('Resume', game.resumeGameplay),
      ('Restart', game.resetFromPause),
      if (game.campaign)
        (
          'Main menu',
          _leaving
              ? null
              : () async {
                  setState(() => _leaving = true);
                  await game.returnToTitle();
                },
        ),
      ('Controls', () => setState(() => _showControls = true)),
      ('Settings', () => setState(() => _showSettings = true)),
    ];

    // Laid out exactly like the main menu (see TitleScreen): frame,
    // wordmark, tagline, ornamental choices and a footer label.
    Widget pauseMenu() => CustomPaint(
      painter: const MenuFramePainter(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          MenuColumn(
            unit: unit,
            size: size,
            children: [
              MenuHeading(unit: unit),
              SizedBox(height: (unit * 3.2).clamp(16, 28)),
              for (final (i, (label, onTap)) in actions.indexed)
                MainMenuChoice(
                  label: label,
                  unit: unit,
                  selected: i == _selection,
                  centered: true,
                  ornamental: true,
                  minimumWidth: math.min(size.width * .52, 300),
                  autofocus: i == 0,
                  onHighlight: () {
                    if (_selection != i) {
                      setState(() => _selection = i);
                    }
                  },
                  onTap: onTap,
                ),
            ],
          ),
          MenuFooter(label: 'UMBRA · PAUSED', unit: unit, size: size),
        ],
      ),
    );

    Widget settings(double width) => SettingsPanel(
      settings: game.settings,
      unit: unit,
      width: width,
      centered: true,
      onBack: () => setState(() => _showSettings = false),
      onCustomize: () => showControlLayoutEditor(context, game.settings),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          _back();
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
              filter: ui.ImageFilter.blur(
                sigmaX: _showSettings ? 8 : 3,
                sigmaY: _showSettings ? 8 : 3,
              ),
              child: ColoredBox(
                color: _showSettings
                    ? const Color(0xA6080A0B)
                    : const Color(0x66080A0B),
              ),
            ),
            AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: _showControls
                  ? KeyedSubtree(
                      key: const ValueKey('controls'),
                      child: ControlsScreen(
                        onBack: () => setState(() => _showControls = false),
                      ),
                    )
                  : _showSettings
                  ? SafeArea(
                      key: const ValueKey('settings'),
                      child: Center(
                        child: SingleChildScrollView(
                          child: settings(
                            math.min(
                              (unit * 70).clamp(340, 620).toDouble(),
                              size.width * .88,
                            ),
                          ),
                        ),
                      ),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('pause-menu'),
                      child: pauseMenu(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
