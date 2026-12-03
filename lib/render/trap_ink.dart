import 'dart:ui';

import '../config/palette.dart';

/// How every trap is drawn: a black silhouette like the rest of the world,
/// and crisp red only on the part that kills (a point, a tooth, an edge,
/// a wire). No blur and no glow, so a trap reads at a glance on fog, in a
/// cave or in the dark.
abstract final class TrapInk {
  /// The body of a trap: wood, iron, stone.
  static final Paint body = Paint()..color = const Color(0xFF060708);

  /// The killing part.
  static final Paint tip = Paint()..color = Palette.trapRed;

  /// A red line along a cutting edge or a wire.
  static Paint edge(double width) => Paint()
    ..color = Palette.trapRed
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = width;

  /// The red point of a spike: the triangle from [tip] back toward its two
  /// shoulders [left] and [right], [part] of the way.
  static Path point(
    Offset tip,
    Offset left,
    Offset right, {
    double part = .45,
  }) => Path()
    ..moveTo(Offset.lerp(tip, left, part)!.dx, Offset.lerp(tip, left, part)!.dy)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo(
      Offset.lerp(tip, right, part)!.dx,
      Offset.lerp(tip, right, part)!.dy,
    )
    ..close();
}
