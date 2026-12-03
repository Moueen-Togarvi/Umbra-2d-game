import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../chapters/chapter.dart';
import '../config/palette.dart';
import '../entities/firefly.dart';

/// Top left, quietly: a small warm light and how many of the chapter's
/// fireflies he has, in the game's own type. It is not always on screen:
/// it comes up when one is taken, stays a few seconds and fades away.
class FireflyCounter extends Component {
  FireflyCounter({required this.chapter, required this.hidden})
    : super(priority: 60);

  final Chapter? Function() chapter;
  final bool Function() hidden;

  final TextPainter _text = TextPainter(textDirection: TextDirection.ltr);
  int _shown = -1;
  double _flash = 0;

  /// Seconds left before it fades out; it shows while this is above zero.
  double _showFor = 0;
  static const double showSeconds = 3.5;
  static const double fadeSeconds = .6;
  double get opacity => (_showFor / fadeSeconds).clamp(0.0, 1.0);

  /// Built once at radius 1 and scaled (see the firefly's own glow).
  final Paint _glow = Paint()
    ..shader = Gradient.radial(Offset.zero, 1, [
      Firefly.amber.withValues(alpha: .6),
      Firefly.amber.withValues(alpha: 0),
    ]);
  final Paint _layer = Paint();
  static final Paint _core = Paint()..color = const Color(0xFFFFF1D6);

  @override
  void update(double dt) {
    super.update(dt);
    _flash = math.max(0, _flash - dt);
    _showFor = math.max(0, _showFor - dt);
  }

  @override
  void render(Canvas canvas) {
    final place = chapter();
    if (place == null || hidden()) return;
    final count = place.fireflyCollected.length;
    if (count != _shown) {
      if (_shown >= 0 && count > _shown) {
        _flash = 1.2;
        _showFor = showSeconds;
      }
      _shown = count;
      _text
        ..text = TextSpan(
          text: '$count / ${Chapter.fireflyCount}',
          style: TextStyle(
            fontFamily: 'Cinzel',
            fontSize: 15,
            letterSpacing: 2,
            color: Palette.brandInk,
            shadows: const [Shadow(color: Color(0xCC000000), blurRadius: 8)],
          ),
        )
        ..layout();
    }
    final alpha = opacity;
    if (alpha <= 0) return;
    // Faded as one, in a layer only as big as the counter (a full-screen
    // layer every frame cost a whole extra pass).
    _layer.color = Color.fromRGBO(0, 0, 0, alpha);
    canvas.saveLayer(Rect.fromLTWH(0, 0, 70 + _text.width, 70), _layer);
    const at = Offset(34, 34);
    final r = 13 + 6 * _flash;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(r)
      ..drawCircle(Offset.zero, 1, _glow)
      ..restore();
    canvas.drawCircle(at, 3, _core);
    _text.paint(canvas, Offset(at.dx + 18, at.dy - _text.height / 2));
    canvas.restore();
  }
}
