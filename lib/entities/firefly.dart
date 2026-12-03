import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';

import '../world/stage.dart';

/// One of a chapter's five fireflies: a small warm light drifting over the
/// path, the one bit of colour in the fog. Some float at walking height,
/// some only a jump reaches. Touched, it is his, with a soft chime.
class Firefly extends PositionComponent {
  Firefly({
    required this.index,
    required Vector2 at,
    required this.stage,
    required this.onCollected,
  }) : _home = at.clone(),
       super(position: at.clone(), priority: 9);

  final int index;
  final Stage stage;
  final void Function(int index) onCollected;
  final Vector2 _home;
  double _time = 0;

  /// Seconds since it was taken, or −1.
  double _taken = -1;
  bool get taken => _taken >= 0;

  /// How close the middle of his body must come.
  static const double reach = .65;

  static const Color amber = Color(0xFFFFC266);

  /// The glow, built once at radius 1 and scaled; its fade is the paint's
  /// alpha (a new gradient every frame churned the web renderer).
  static final Paint _glow = Paint()
    ..shader = Gradient.radial(
      Offset.zero,
      1,
      [
        amber.withValues(alpha: .85),
        amber.withValues(alpha: .28),
        amber.withValues(alpha: 0),
      ],
      const [0, .35, 1],
    );
  static final Paint _core = Paint()..color = const Color(0xFFFFF1D6);

  @override
  void update(double dt) {
    super.update(dt);
    _time += dt;
    if (taken) {
      _taken += dt;
      // It rises and fades away.
      position.y -= dt * .8;
      if (_taken > .7) removeFromParent();
      return;
    }
    // A slow lazy drift about its place.
    position.setValues(
      _home.x + math.sin(_time * .9 + index) * .12,
      _home.y + math.sin(_time * 1.7 + index * 2) * .07,
    );
    final boy = stage.player;
    if (!boy.isMounted || boy.isDead) return;
    if ((boy.body.position - position).length < reach) {
      _taken = 0;
      onCollected(index);
      cue('chime', weight: .7, at: position);
    }
  }

  @override
  void render(Canvas canvas) {
    final fade = taken ? (1 - _taken / .7).clamp(0.0, 1.0) : 1.0;
    final pulse = .75 + .25 * math.sin(_time * 3.1 + index);
    final r = .5 * pulse * (taken ? 1 + _taken : 1);
    _glow.color = Color.fromRGBO(255, 255, 255, fade);
    canvas
      ..save()
      ..scale(r)
      ..drawCircle(Offset.zero, 1, _glow)
      ..restore();
    _core.color = const Color(0xFFFFF1D6).withValues(alpha: fade);
    canvas.drawCircle(Offset.zero, .06, _core);
  }
}
