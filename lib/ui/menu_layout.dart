import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/palette.dart';

/// The column every framed menu (title, pause, chapter complete) lays its
/// words in: centred, scrolling when the screen is short, never wider than
/// 430 or 82% of the screen.
class MenuColumn extends StatelessWidget {
  const MenuColumn({
    super.key,
    required this.unit,
    required this.size,
    required this.children,
  });

  final double unit;
  final Size size;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: unit * 3),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: math.min(size.width * .82, 430),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// UMBRA and its tagline, as the title and pause menus head their choices.
class MenuHeading extends StatelessWidget {
  const MenuHeading({super.key, required this.unit});

  final double unit;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      Text(
        'UMBRA',
        semanticsLabel: 'Umbra',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cinzel',
          fontSize: (unit * 7.2).clamp(34, 64),
          fontWeight: FontWeight.w400,
          letterSpacing: (unit * 1.8).clamp(7, 15),
          color: Palette.brandInk,
          shadows: const [Shadow(color: Color(0x66000000), blurRadius: 16)],
        ),
      ),
      SizedBox(height: unit * .5),
      Text(
        'A child lost between dusk and dawn',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cormorant',
          fontStyle: FontStyle.italic,
          fontSize: (unit * 3.3).clamp(15, 22),
          color: Palette.brandInk.withValues(alpha: .82),
          shadows: const [Shadow(color: Color(0x99000000), blurRadius: 8)],
        ),
      ),
    ],
  );
}

/// The small label at the foot of a framed menu ("UMBRA · PAUSED"). Must
/// be a direct child of the menu's [Stack].
class MenuFooter extends StatelessWidget {
  const MenuFooter({
    super.key,
    required this.label,
    required this.unit,
    required this.size,
  });

  final String label;
  final double unit;
  final Size size;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: size.height * .075,
    child: IgnorePointer(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cinzel',
          fontSize: (unit * 1.4).clamp(8, 11),
          letterSpacing: 1,
          color: Palette.brandInk.withValues(alpha: .92),
          shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 6)],
        ),
      ),
    ),
  );
}
