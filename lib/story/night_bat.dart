import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';

import '../combat/combat_target.dart';
import '../entities/player.dart';
import '../world/stage.dart';

enum NightBatMode { hang, drop, swoop, climb, dead }

/// One big bat, roosting upside down over the path. When the boy comes near
/// it shivers, eyes flaring, drops, and swoops through head height at him;
/// missed, it climbs away and comes round again. Its touch kills him unless
/// he is dashing. One star, or a cut as it comes in, ends it in a puff of
/// ash. A death of the boy's puts it back on its perch.
class NightBat extends PositionComponent
    implements CombatTarget, CombatTelegraph {
  NightBat({required Vector2 perch, required this.stage})
    : perch = perch.clone(),
      super(position: perch.clone(), priority: 8);

  final Vector2 perch;
  final Stage stage;

  NightBatMode mode = NightBatMode.hang;
  double _time = 0;
  double _clock = 0;
  final Vector2 _velocity = Vector2.zero();
  Vector2 _aim = Vector2.zero();
  double _facing = -1;
  bool _sawDeath = false;
  final List<(Vector2, Vector2)> _ash = [];
  final math.Random _random = math.Random(5);

  static const String hangArt = 'creatures/bat_hang.png';
  static const String upArt = 'creatures/bat_up.png';
  static const String downArt = 'creatures/bat_down.png';
  static List<String> get arts => [hangArt, upArt, downArt];

  static const double wake = 5, swoopSpeed = 6.2, climbSpeed = 3.4;

  bool get alive => mode != NightBatMode.dead;

  @override
  Vector2 get combatPosition => position;

  @override
  bool get canReceiveCombatHit => isMounted && alive;

  @override
  bool get killedByHit => true;

  @override
  bool get isTelegraphing => mode == NightBatMode.drop;

  @override
  void receiveCombatHit(CombatHit hit) {
    if (!alive) return;
    mode = NightBatMode.dead;
    _clock = 0;
    _ash.clear();
    for (var i = 0; i < 14; i++) {
      final a = _random.nextDouble() * math.pi * 2;
      final v = .6 + _random.nextDouble() * 1.4;
      _ash.add((
        position.clone(),
        Vector2(math.cos(a) * v + hit.direction * .8, math.sin(a) * v - .6),
      ));
    }
    cue('bat', weight: .8, at: position);
  }

  /// Back on the perch, asleep.
  void reset() {
    mode = NightBatMode.hang;
    position.setFrom(perch);
    _velocity.setZero();
    _clock = 0;
    _ash.clear();
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (dt <= 0) return;
    _time += dt;
    _clock += dt;
    final boy = stage.player;
    if (!boy.isMounted) return;
    // His death undoes the fight: a respawn finds it roosting again.
    if (boy.isDead && !_sawDeath) _sawDeath = true;
    if (!boy.isDead && _sawDeath) {
      _sawDeath = false;
      reset();
      return;
    }
    final target = boy.body.position + Vector2(0, -.35);
    switch (mode) {
      case NightBatMode.hang:
        final d = target - position;
        if (!boy.isDead && d.x.abs() < wake && d.y.abs() < 4) {
          mode = NightBatMode.drop;
          _clock = 0;
          cue('bat', weight: .5, at: position);
        }
      case NightBatMode.drop:
        // A shiver on the perch, eyes flaring: the warning.
        if (_clock >= .38) {
          mode = NightBatMode.swoop;
          _clock = 0;
          _aim = target.clone();
          _facing = (_aim.x - position.x).sign;
          _velocity
            ..setFrom(_aim - position)
            ..normalize()
            ..scale(swoopSpeed);
        }
      case NightBatMode.swoop:
        position.addScaled(_velocity, dt);
        // Past where he stood it pulls up, so it skims away, not plunges.
        final beyond = (position.x - _aim.x) * _facing;
        if (beyond > 0) _velocity.y -= 9 * dt;
        final passed = beyond > 1.6;
        if (passed || _clock > 1.6) {
          mode = NightBatMode.climb;
          _clock = 0;
        }
      case NightBatMode.climb:
        final roost = Vector2(position.x, perch.y + .2);
        final to = roost - position;
        if (to.length < .15 || _clock > 1.4) {
          // Round again if he is still near; otherwise home to roost.
          final d = target - position;
          if (!boy.isDead && d.x.abs() < wake + 2 && d.y.abs() < 4) {
            mode = NightBatMode.drop;
            _clock = 0;
          } else {
            mode = NightBatMode.climb;
            final home = perch - position;
            if (home.length < .2) {
              reset();
            } else {
              position.addScaled(home.normalized(), climbSpeed * dt);
            }
          }
        } else {
          position.addScaled(to.normalized(), climbSpeed * dt);
          position.x += _facing * 1.2 * dt;
        }
      case NightBatMode.dead:
        for (var i = 0; i < _ash.length; i++) {
          final (p, v) = _ash[i];
          _ash[i] = (p + v * dt, v + Vector2(0, 1.6 * dt));
        }
    }
    // Its touch.
    if (alive &&
        mode != NightBatMode.hang &&
        !boy.isDead &&
        (boy.body.position + Vector2(0, -.2) - position).length < .55) {
      boy.receiveEnemyHit(direction: _facing);
    }
  }

  static final Paint _ink = Paint()..color = const Color(0xFF060708);
  static final Paint _eye = Paint()..color = const Color(0xFFFF2028);
  final Paint _image = Paint()..filterQuality = FilterQuality.low;

  @override
  void render(Canvas canvas) {
    if (mode == NightBatMode.dead) {
      final fade = (1 - _clock / 1.1).clamp(0.0, 1.0);
      if (fade <= 0) return;
      _ink.color = Color.fromRGBO(40, 38, 36, fade);
      for (final (p, _) in _ash) {
        final at = p - position;
        canvas.drawCircle(Offset(at.x, at.y), .035, _ink);
      }
      _ink.color = const Color(0xFF060708);
      return;
    }
    final hanging = mode == NightBatMode.hang || mode == NightBatMode.drop;
    final shiver = mode == NightBatMode.drop
        ? math.sin(_clock * 70) * .03
        : 0.0;
    canvas.save();
    canvas.translate(shiver, 0);
    final String art;
    final double w, h;
    if (hanging) {
      art = hangArt;
      h = .72;
      w = h * 112 / 208;
    } else {
      final up = (_time * 11).floor().isEven;
      art = up ? upArt : downArt;
      w = 1.05;
      h = up ? w * 168 / 253 : w * 128 / 322;
    }
    if (Flame.images.containsKey(art)) {
      final image = Flame.images.fromCache(art);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        _image,
      );
    } else {
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: w, height: h * .6),
        _ink,
      );
    }
    // Two red points, flaring as it shivers on the perch.
    final flare = mode == NightBatMode.drop ? 1.8 : 1.0;
    final eyeY = hanging ? h * .32 : -h * .05;
    for (final side in const [-1.0, 1.0]) {
      canvas.drawCircle(Offset(side * .03, eyeY), .014 * flare, _eye);
    }
    canvas.restore();
  }

  /// For tests and the pilot: whether the boy at [boy] is in its reach now.
  bool reaches(Player boy) =>
      alive && (boy.body.position - position).length < 1.2;
}
