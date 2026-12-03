import 'dart:math' as math;

import 'package:flame_forge2d/flame_forge2d.dart';

import '../entities/physics_props.dart';
import '../entities/water_props.dart' show Coffin, FloatingLog;
import '../config/game_config.dart';
import '../physics/shape_clearance.dart';
import 'character_rig.dart';
import 'rope_grips.dart';

enum InteractionMode { none, pushing, pulling, hanging, swinging, climbing }

/// Owns interaction constraints, with no dependency on the player controller.
/// Call after the world step, before locomotion. A constrained hang/swing/climb
/// owns movement; pulling leaves bounded ground locomotion with the controller.
///
/// As in LIMBO, ledges and ropes are caught automatically when the child is
/// in the air and reaches them; only grabbing an object needs the action
/// button. Jump kicks off a rope or climbs a ledge; down lets go.
class CharacterInteractions {
  CharacterInteractions({
    required this.world,
    required this.playerBody,
    required this.width,
    required this.height,
    this.pullForce = GameConfig.pullForceNewtons,
    this.swingAcceleration = GameConfig.swingAcceleration,
  });

  final Forge2DWorld world;
  final Body playerBody;
  final double width, height, pullForce, swingAcceleration;
  InteractionMode mode = InteractionMode.none;
  PhysicsCrate? grabbedCrate;
  SwingRope? attachedRope;
  Body? pushResistanceBody;

  /// How far the arms currently brace out in front of the body, metres:
  /// the push reach extends past it.
  double braceLength = 0;
  MotorJoint? _motor;
  DistanceJoint? _ropeHand;

  /// Where on the body the rope is held, in body-local metres. A rope caught
  /// low is drawn in until it runs down his front, held at the head and
  /// the chest.
  Vector2? _ropeHold;
  Vector2? _ropeHoldTarget;
  double _ropeFacing = 1;
  static const double _ropePullSpeed = 1.1;

  /// Where along the rope each hand holds, climbing hand over hand.
  final RopeGrips ropeGrips = RopeGrips();

  /// +1 climbing up the rope, -1 down, 0 holding still.
  double ropeClimb = 0;
  double _ropeLetGo = 0;
  double _ropeClimbClock = 0;
  Vector2? _crateGripLocal;
  Body? _ledgeBody;
  Vector2? _ledgeLocal;
  double _ledgeFacing = 1;

  /// Mantle progress (0 to 1) and the physical position where it began.
  double _climbProgress = 0;
  final Vector2 _climbStart = Vector2.zero();
  bool releasedThisStep = false;
  bool _requireInteractRelease = false;

  /// After letting go of a ledge or rope, the hands stay off it for a moment
  /// so the child does not catch the same hold again on the way down.
  double _catchCooldown = 0;
  static const double _catchCooldownSeconds = 0.4;
  double _hopCooldown = 0;

  bool get controlsMotion =>
      mode == InteractionMode.hanging ||
      mode == InteractionMode.swinging ||
      mode == InteractionMode.climbing;

  /// Pulling backs away while the chest and hands still face the held object.
  double? get facingOverride {
    if (grabbedCrate?.isReady ?? false) {
      return (grabbedCrate!.body.position.x - playerBody.position.x).sign;
    }
    if (_ledgeBody?.isValid ?? false) return _ledgeFacing;
    // On a rope he keeps facing the way he caught it, whichever way it swings.
    if (attachedRope != null) return _ropeFacing;
    return null;
  }

  Vector2? get gripWorld {
    if (attachedRope?.isReady ?? false) return attachedRope!.grip;
    if (grabbedCrate?.isReady ?? false) {
      return grabbedCrate!.body.worldPoint(_crateGripLocal!);
    }
    if (_ledgeBody?.isValid ?? false) {
      final grip = _ledgeBody!.worldPoint(_ledgeLocal!);
      if (mode != InteractionMode.climbing) return grip;
      // Climbing, the hands hold the corner while he pulls up, then slide
      // onto the top beside him and press down to push him over it.
      final double press = _smoothstep((_climbProgress - 0.55) / 0.3);
      final brace = Vector2(
        playerBody.position.x + _ledgeFacing * 0.07,
        grip.y,
      );
      return grip + (brace - grip) * press;
    }
    return _pushGrip?.clone();
  }

  /// How far through climbing onto a ledge he is, 0 to 1, or null.
  double? get climbProgress =>
      mode == InteractionMode.climbing ? _climbProgress : null;

  /// Climbing onto a ledge, where each foot (front, back) is planted on
  /// its top, or null where that foot is not yet up: the front knee comes
  /// up onto it first, the back foot follows, and both walk in to stand.
  List<Vector2?>? get climbFeet {
    if (mode != InteractionMode.climbing || !(_ledgeBody?.isValid ?? false)) {
      return null;
    }
    final corner = _ledgeBody!.worldPoint(_ledgeLocal!);
    final double p = _climbProgress;
    final double f = _ledgeFacing;
    final double walkIn = _smoothstep((p - 0.75) / 0.25);
    final double stand = corner.x + f * (width / 2 + 0.14);
    Vector2 on(double x) => Vector2(x, corner.y);
    return [
      p >= 0.45
          ? on(_mix(corner.x + f * 0.10, stand + f * 0.09, walkIn))
          : null,
      p >= 0.72
          ? on(_mix(corner.x + f * 0.03, stand - f * 0.08, walkIn))
          : null,
    ];
  }

  static double _smoothstep(double t) {
    final double x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  Vector2? _pushGrip;

  /// On a rope, the front and back hands' grips on it, world metres. A hand
  /// moving to a new grip comes off the rope towards the body.
  List<Vector2>? get ropeHands {
    final rope = attachedRope;
    if (rope == null || !rope.isReady) return null;
    return [
      for (var i = 0; i < 2; i++)
        rope.pointAt(ropeGrips.arcs[i]) +
            Vector2(-_ropeFacing * 0.045 * ropeGrips.lift(i), 0),
    ];
  }

  /// On a rope with enough of it hanging below him, where his feet clamp
  /// it: in front of the shins, the knees bent, pumping as he climbs.
  Vector2? get ropeFeet {
    final rope = attachedRope;
    if (rope == null || !rope.isReady) return null;
    if (rope.length - rope.holdLength < 0.95) return null;
    final double pump = ropeClimb == 0
        ? 0
        : 0.5 + 0.5 * math.sin(_ropeClimbClock * 2 * math.pi * 1.6);
    return playerBody.worldPoint(
      Vector2(_ropeFacing * height * 0.12, height * (0.36 - 0.07 * pump)),
    );
  }

  void update(
    double dt, {
    required double axis,
    required double facing,
    required bool grounded,
    required bool interactPressed,
    required bool interactHeld,
    required bool jumpPressed,
    bool downHeld = false,
    bool upHeld = false,
    bool jumped = false,
  }) {
    releasedThisStep = false;
    _catchCooldown = math.max(0, _catchCooldown - dt);
    _hopCooldown = math.max(0, _hopCooldown - dt);
    if (!interactHeld) _requireInteractRelease = false;
    pushResistanceBody = null;
    _pushGrip = null;
    if (!playerBody.isValid || !playerBody.isEnabled) {
      release();
      return;
    }
    if (mode == InteractionMode.pushing) mode = InteractionMode.none;

    if (mode == InteractionMode.swinging) {
      final rope = attachedRope;
      // Down at the bottom of the rope, held a moment, lets go.
      final bool atBottom =
          rope != null && rope.holdLength >= rope.length - 0.1 - 1e-6;
      _ropeLetGo = downHeld && atBottom ? _ropeLetGo + dt : 0;
      if (!(rope?.isReady ?? false) ||
          jumpPressed ||
          _ropeLetGo >= GameConfig.ropeLetGoSeconds) {
        release();
        releasedThisStep = true;
        _catchCooldown = _catchCooldownSeconds;
        // Kicking off with jump is a real push from the legs against the
        // rope: the swing's momentum is kept and some lift is added.
        if (jumpPressed) {
          playerBody.applyLinearImpulse(
            Vector2(0, -GameConfig.ropeJumpSpeed * playerBody.mass),
          );
        }
      } else {
        _settleRopeHold(dt);
        // Climbing: up and down change how much rope is above the hold.
        ropeClimb = 0;
        if (upHeld && rope!.holdLength > SwingRope.minimumHold + 1e-6) {
          rope.holdLength -= GameConfig.ropeClimbUpSpeed * dt;
          ropeClimb = 1;
        } else if (downHeld && !atBottom) {
          rope!.holdLength = math.min(
            rope.length - 0.1,
            rope.holdLength + GameConfig.ropeClimbDownSpeed * dt,
          );
          ropeClimb = -1;
        }
        if (ropeClimb != 0) _ropeClimbClock += dt;
        ropeGrips.update(
          rope!.holdLength,
          dt,
          top: SwingRope.minimumHold - 0.25,
          end: rope.length - 0.03,
        );
        rope.clamp = ropeFeet;
        final radius = playerBody.position - attachedRope!.anchor;
        final tangent = Vector2(radius.y, -radius.x)..normalize();
        if (playerBody.linearVelocity.length < 8) {
          playerBody.applyForce(
            tangent * (axis * playerBody.mass * swingAcceleration),
          );
        }
      }
      return;
    }

    if (mode == InteractionMode.hanging || mode == InteractionMode.climbing) {
      final bool awayFromWall =
          mode == InteractionMode.hanging && axis * _ledgeFacing < -0.5;
      if (!(_ledgeBody?.isValid ?? false) || downHeld || awayFromWall) {
        release();
        releasedThisStep = true;
        _catchCooldown = _catchCooldownSeconds;
      } else if (mode == InteractionMode.hanging &&
          (jumpPressed || axis * _ledgeFacing > 0.5)) {
        _beginClimb();
      }
      if (mode == InteractionMode.climbing) _advanceClimb(dt);
      return;
    }

    if (mode == InteractionMode.pulling) {
      if (!(grabbedCrate?.isReady ?? false) ||
          !interactHeld ||
          jumpPressed ||
          !_crateHandsCanReach(gripWorld!, facingOverride ?? facing)) {
        release();
        releasedThisStep = true;
        if (interactHeld) _requireInteractRelease = true;
      } else {
        pushResistanceBody = grabbedCrate!.body;
      }
      return;
    }

    // Holding the action button near an object takes hold of it.
    if (grounded &&
        !_requireInteractRelease &&
        (interactPressed || interactHeld)) {
      // Far enough for a crate he has just been pushing at arm's length.
      final crateHit = _crateInReach(
        facing,
        width / 2 + GameConfig.pushBraceMeters + 0.06,
      );
      if (crateHit != null) {
        _grabCrate(crateHit);
        return;
      }
    }

    // In the air, ropes and ledges within reach are caught automatically.
    // A ledge is only caught when the child is not steering away from it.
    if (!grounded && _catchCooldown <= 0 && !downHeld) {
      final rope = _ropeInReach(facing);
      if (rope != null) {
        _grabRope(rope.$1, rope.$2, rope.$3, facing);
        return;
      }
      if (axis * facing >= 0 && _grabLedge(facing)) return;
      // Only in a jump he made: walking off an edge is a fall, not a hop.
      if (jumped && axis * facing > 0.3) _hopOnto(facing);
    }

    if (grounded && axis != 0) {
      final crateHit = _crateInReach(
        axis.sign,
        width / 2 + braceLength + 0.025,
      );
      if (crateHit != null) {
        mode = InteractionMode.pushing;
        pushResistanceBody = crateHit.shape.body;
        _pushGrip = crateHit.point;
      }
    }
  }

  RayHit? _solidRay(Vector2 origin, Vector2 translation) {
    RayHit? closest;
    world.castRay(origin, translation, (hit) {
      if (hit.shape.body == playerBody || hit.shape.isSensor) return -1;
      if (closest == null || hit.fraction < closest!.fraction) closest = hit;
      return hit.fraction;
    });
    return closest;
  }

  /// Whether holding the action now would take hold of a crate (or one is
  /// held): the touch screen shows its grab button only then.
  bool canGrabCrate(double facing) =>
      mode == InteractionMode.pulling ||
      (playerBody.isValid &&
          _crateInReach(
                facing,
                width / 2 + GameConfig.pushBraceMeters + 0.06,
              ) !=
              null);

  RayHit? _crateInReach(double direction, double reach) {
    final hit = _solidRay(
      playerBody.position + Vector2(0, height * 0.03),
      Vector2(direction * reach, 0),
    );
    final crate = hit?.shape.body.userData;
    if (crate is! PhysicsCrate) return null;
    // A shoulder-height grip near the crate's upper rim lets both arms carry
    // the load. A second ray checks this actual point rather than inventing it.
    final gripY = math.max(
      playerBody.position.y - height * 0.065,
      crate.body.position.y - crate.size.y / 2 + 0.04,
    );
    final upperHit = _solidRay(
      Vector2(playerBody.position.x, gripY),
      Vector2(direction * reach, 0),
    );
    return upperHit?.shape.body == crate.body &&
            _crateHandsCanReach(upperHit!.point, direction)
        ? upperHit
        : null;
  }

  /// A shoulder's world position when standing upright, from the rig.
  Vector2 _shoulder(double facing, {required bool front}) {
    final local = CharacterRig.restShoulder(front: front);
    return playerBody.position +
        Vector2(local.x * facing * height, local.y * height);
  }

  /// [slack] allows for the shoulders shrugging up and the arms stretching
  /// as the hands close on a hold that is just out of reach.
  bool _handCanReach(Vector2 grip, double facing, {double slack = 0.025}) =>
      (grip - _shoulder(facing, front: true)).length <=
      height * CharacterRig.armReach + slack;

  /// Both hands on the grip, allowing for the body leaning towards it.
  bool _crateHandsCanReach(Vector2 grip, double facing) {
    final reach = height * CharacterRig.armReach + 0.03;
    final lean = Vector2(facing * height * 0.06, 0);
    return (grip - _shoulder(facing, front: true) - lean).length < reach &&
        (grip + Vector2(0, 0.02) - _shoulder(facing, front: false) - lean)
                .length <
            reach;
  }

  void _grabCrate(RayHit hit) {
    grabbedCrate = hit.shape.body.userData! as PhysicsCrate;
    _crateGripLocal = grabbedCrate!.body.localPoint(hit.point);
    _motor = world.physicsWorld.createMotorJoint(
      MotorJointDef(
        bodyA: playerBody,
        bodyB: grabbedCrate!.body,
        linearOffset: playerBody.localPoint(grabbedCrate!.body.position),
        maxForce: pullForce,
        maxTorque: 35,
        correctionFactor: 0.15,
        collideConnected: true,
      ),
    );
    mode = InteractionMode.pulling;
  }

  /// The nearest point of any rope, anywhere along it, from overhead down
  /// to the shoulders, within the arms' reach and not behind a wall.
  (SwingRope, Vector2, double)? _ropeInReach(double facing) {
    final shoulder = _shoulder(facing, front: true);
    // Reaching up for a rope the shoulders shrug, which buys a little reach.
    final double reach =
        height * (CharacterRig.armReach + CharacterRig.hangShrug * 0.7);
    (SwingRope, Vector2, double)? nearest;
    var distance = reach;
    final seen = <SwingRope>{};
    // A rope's bodies are its anchor and its bob; anywhere between them is
    // rope, so look for either within a rope's length.
    for (final shape in world.overlapAabb(
      Aabb(
        shoulder - Vector2(reach + 0.5, 8),
        shoulder + Vector2(reach + 0.5, reach),
      ),
    )) {
      final data = shape.body.userData;
      if (data is! SwingRope || !data.isReady || !seen.add(data)) continue;
      final (point, arc) = data.nearestOnRope(
        shoulder,
        from: SwingRope.minimumHold,
      );
      final localGrip = playerBody.localPoint(point);
      if (localGrip.y < -height * 0.45 || localGrip.y > -height * 0.05) {
        continue;
      }
      final separation = (point - shoulder).length;
      if (separation >= distance ||
          (point - _shoulder(facing, front: false)).length >= reach) {
        continue;
      }
      final obstruction = _solidRay(shoulder, point - shoulder);
      if (obstruction == null || obstruction.shape.body.userData == data) {
        nearest = (data, point, arc);
        distance = separation;
      }
    }
    return nearest;
  }

  void _grabRope(SwingRope rope, Vector2 point, double arc, double facing) {
    attachedRope = rope;
    _ropeFacing = facing;
    rope.catchAt(point, arc);
    // Capture the actual grip instead of yanking the body to an imagined
    // hold: entry keeps its position and velocity. The hold then moves to
    // the front of the head over a moment, which the solver turns into the
    // body settling below and behind the rope, hugging it.
    _ropeHold = playerBody.localPoint(rope.grip);
    _ropeHoldTarget = Vector2(facing * height * 0.14, -height * 0.30);
    ropeGrips.reset(rope.holdLength);
    ropeClimb = 0;
    _ropeLetGo = 0;
    _attachRopeHand();
    mode = InteractionMode.swinging;
  }

  void _attachRopeHand() {
    if (_ropeHand?.isValid ?? false) _ropeHand!.destroy();
    _ropeHand = world.physicsWorld.createDistanceJoint(
      DistanceJointDef(
        bodyA: attachedRope!.bob,
        bodyB: playerBody,
        localAnchorB: _ropeHold!,
        length: 0.015,
        collideConnected: false,
      ),
    );
  }

  void _settleRopeHold(double dt) {
    final hold = _ropeHold, target = _ropeHoldTarget;
    if (hold == null || target == null) return;
    final Vector2 delta = target - hold;
    if (delta.length < 1e-4) return;
    final double step = math.min(delta.length, _ropePullSpeed * dt);
    hold.add(delta.normalized() * step);
    _attachRopeHand();
  }

  /// The most a box or step's top may stand above his feet for a jump at
  /// it to carry him on up, metres.
  static const double hopReach = 0.6;

  /// The tallest thing (top above the ground in front of it) a hop carries
  /// him onto, metres; anything taller he must catch by its edge.
  static const double hopMaxHeight = 1.25;

  /// Jumping at a crate about as tall as the jump: at the top
  /// of the jump, steering into it with its top a little above his feet,
  /// he is carried up and over its edge instead of bumping off the corner.
  /// It changes only his own velocity, so a light crate is not shoved, and
  /// it never lifts him onto anything taller than [hopReach] above his feet
  /// (those he catches and climbs, see [_grabLedge]).
  bool _hopOnto(double facing) {
    if (_hopCooldown > 0) return false;
    final Vector2 velocity = playerBody.linearVelocity;
    final position = playerBody.position;
    final double feet = position.y + height / 2;
    final wall = _solidRay(
      Vector2(position.x, feet - 0.1),
      Vector2(facing * (width / 2 + 0.3), 0),
    );
    // Boxes on the ground only (crates, carts): walls and banks are caught
    // by their edge and climbed, things afloat (a log, a coffin) are boarded
    // with care, and other props have their own rules.
    final Object? box = wall?.shape.body.userData;
    if (wall == null ||
        wall.normal.x * facing > -0.7 ||
        box is! PhysicsCrate ||
        box is FloatingLog ||
        box is Coffin) {
      return false;
    }
    final top = _solidRay(
      Vector2(wall.point.x + facing * 0.12, feet - hopReach - 0.05),
      Vector2(0, hopReach + 0.1),
    );
    if (top == null ||
        top.shape.body != wall.shape.body ||
        top.normal.y > -0.9) {
      return false;
    }
    final double rise = feet - top.point.y;
    if (rise <= 0.01 || rise > hopReach) return false;
    // Only things about as tall as the jump (a crate, a step): a taller
    // bank is caught by its edge and climbed, as in LIMBO.
    final floor = _solidRay(
      Vector2(wall.point.x - facing * 0.06, top.point.y + 0.05),
      Vector2(0, hopMaxHeight + 0.6),
    );
    if (floor == null || floor.point.y - top.point.y > hopMaxHeight) {
      return false;
    }
    final stand = Vector2(
      wall.point.x + facing * (width / 2 + 0.1),
      top.point.y - height / 2 - 0.03,
    );
    if (!_clearAt(stand)) return false;
    // Up by enough to clear the edge by a few centimetres, and on over it.
    // Against its face, straight up and only a nudge forward (no shove for
    // a light crate); a step away, high enough to clear the edge before he
    // reaches the face, so he never bumps its upper corner and tips it.
    // Already rising fast enough, nothing changes.
    final double g = GameConfig.gravityMetersPerSecondSquared;
    final double clear = rise + 0.08;
    final double apex = math.sqrt(2 * g * clear);
    final double gap = math.max(
      0,
      (wall.point.x - position.x) * facing - width / 2,
    );
    final double forward;
    final double needed;
    if (gap < 0.06) {
      forward = 0.4;
      needed = apex * 1.05;
    } else {
      // Slowed a little, so he comes down on its top, not past it.
      forward = (velocity.x * facing).clamp(1.2, 1.4).toDouble();
      final double t = gap / forward;
      needed = math.min(
        math.sqrt(2 * g * (clear + 0.15)),
        math.max(apex, clear / t + 0.5 * g * t),
      );
    }
    playerBody.linearVelocity = Vector2(
      facing * forward,
      math.min(velocity.y, -needed),
    );
    _hopCooldown = 0.35;
    return true;
  }

  bool _grabLedge(double facing) {
    if (playerBody.linearVelocity.y < -2) return false;
    final position = playerBody.position;
    final wall = _solidRay(
      position - Vector2(0, height * 0.10),
      Vector2(facing * (width / 2 + 0.35), 0),
    );
    if (wall == null ||
        wall.normal.x * facing > -0.75 ||
        wall.shape.body.type == BodyType.dynamic ||
        wall.shape.body.userData is SwingRope) {
      return false;
    }
    final top = _solidRay(
      Vector2(wall.point.x + facing * 0.12, position.y - height * 0.80),
      Vector2(0, height * 0.85),
    );
    if (top == null ||
        top.shape.body != wall.shape.body ||
        top.normal.y > -0.9) {
      return false;
    }
    final ledge = Vector2(wall.point.x, top.point.y);
    if (!_handCanReach(ledge, facing, slack: 0.13)) return false;
    final stand =
        ledge + Vector2(facing * (width / 2 + 0.14), -height / 2 - 0.035);
    if (!_clearAt(stand)) return false;
    _ledgeBody = wall.shape.body;
    _ledgeLocal = _ledgeBody!.localPoint(ledge);
    _ledgeFacing = facing;
    final hang = ledge + Vector2(-facing * (width / 2 + 0.04), height * 0.35);
    _motor = world.physicsWorld.createMotorJoint(
      MotorJointDef(
        bodyA: _ledgeBody!,
        bodyB: playerBody,
        linearOffset: _ledgeBody!.localPoint(hang),
        maxForce: playerBody.mass * world.gravity.length * 3,
        maxTorque: 0,
        correctionFactor: 0.18,
        collideConnected: true,
      ),
    );
    mode = InteractionMode.hanging;
    return true;
  }

  bool _clearAt(Vector2 centre) {
    // Chain loops report boundary contacts, not their filled interior. A
    // destination entirely inside cave rock must also be rejected.
    for (final body in world.bodies) {
      final region = body.userData;
      if (region is SolidOutline &&
          pointInsideOutline(body.localPoint(centre), region.solidOutline)) {
        return false;
      }
    }
    final extent = Vector2(width / 2 - 0.025, height / 2 - 0.025);
    final bounds = Aabb(centre - extent, centre + extent);
    final Filter mine = playerBody.shapes.first.filter;
    for (final shape in world.overlapAabb(bounds)) {
      if (shape.body == playerBody || shape.isSensor) continue;
      // Only what he would bump into is in the way: not a rope's end
      // swinging past, a chain link or a limb of something limp.
      final Filter theirs = shape.filter;
      if ((theirs.maskBits & mine.categoryBits) == 0 ||
          (theirs.categoryBits & mine.maskBits) == 0) {
        continue;
      }
      if (capsuleOverlapsShape(shape, centre, width, height)) return false;
    }
    return true;
  }

  /// The capsule rises beside the wall before crossing its top. Collisions
  /// remain enabled throughout; only gravity is suspended during the pull.
  void _beginClimb() {
    if (_motor?.isValid ?? false) _motor!.destroy();
    _motor = null;
    mode = InteractionMode.climbing;
    _climbProgress = 0;
    _climbStart.setFrom(playerBody.position);
    playerBody.gravityScale = 0;
  }

  void _endClimb() {
    if (playerBody.isValid) playerBody.gravityScale = 1;
  }

  Vector2 _climbPath(double p, Vector2 corner) {
    final stand = _standOn(corner);
    final beside = Vector2(_climbStart.x, stand.y);
    if (p < 0.65) {
      return _climbStart + (beside - _climbStart) * _smoothstep(p / 0.65);
    }
    return beside + (stand - beside) * _smoothstep((p - 0.65) / 0.35);
  }

  Vector2 _standOn(Vector2 corner) => Vector2(
    corner.x + _ledgeFacing * (width / 2 + 0.14),
    corner.y - height / 2 - 0.015,
  );

  void _advanceClimb(double dt) {
    final corner = _ledgeBody!.worldPoint(_ledgeLocal!);
    final progress = math.min(
      1.0,
      _climbProgress + dt / GameConfig.climbSeconds,
    );
    final next = _climbPath(progress, corner);
    // Check both the destination and this step, even late in the mantle.
    // A moving prop can invalidate a previously clear landing at any moment.
    if (!_clearAt(_standOn(corner)) || !_clearAt(next)) {
      release();
      playerBody.linearVelocity = Vector2.zero();
      releasedThisStep = true;
      _catchCooldown = 0.35;
      return;
    }
    if (_climbProgress >= 1 && (next - playerBody.position).length < 0.025) {
      release();
      playerBody.linearVelocity = Vector2.zero();
      return;
    }
    _climbProgress = progress;
    final velocity = (next - playerBody.position) / dt;
    // Solver contacts retain authority if a moving obstacle crosses the path.
    if (velocity.length > 4) velocity.scale(4 / velocity.length);
    playerBody.linearVelocity = velocity;
  }

  /// Destroying constraints preserves the body's physical release velocity.
  void release() {
    attachedRope?.letGo();
    _endClimb();
    ropeClimb = 0;
    _ropeLetGo = 0;
    if (_motor?.isValid ?? false) _motor!.destroy();
    if (_ropeHand?.isValid ?? false) _ropeHand!.destroy();
    _motor = null;
    _ropeHand = null;
    _ropeHold = null;
    _ropeHoldTarget = null;
    grabbedCrate = null;
    attachedRope = null;
    _crateGripLocal = null;
    _ledgeBody = null;
    _ledgeLocal = null;
    _pushGrip = null;
    pushResistanceBody = null;
    mode = InteractionMode.none;
  }

  void dispose() => release();
}
