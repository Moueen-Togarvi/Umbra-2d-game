import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/flame.dart';
import 'package:flame/game.dart' show FlameGame;

import '../config/palette.dart';
import 'figures.dart';

/// How the cottage is dressed: its door, a colour grade over the wall art
/// and how bright its windows glow. Chosen 2026-11-23: [midnight].
class CottageStyle {
  const CottageStyle({
    required this.name,
    this.door = const Color(0xFF323435),
    this.seam = const Color(0xFF1E2021),
    this.metal = const Color(0xFF1A1A1C),
    this.handle = const Color(0xFF2A2A2C),
    this.planks = 0,
    this.grade,
    this.glow = 1,
    this.edgeLight = .5,
  });

  final String name;

  /// The door's paint or wood, the dark seams between its planks, its iron
  /// straps and its ring pull. With no planks it is one flat panel.
  final Color door, seam, metal, handle;
  final int planks;

  /// Laid over the cottage art; null leaves it as baked.
  final ColorFilter? grade;

  /// Window and lamp brightness, and the light round a shut door's edges.
  final double glow, edgeLight;

  /// Old midnight-blue paint on planks and a brass ring pull; the walls in
  /// the main menu's cool blue-grey mist.
  static const midnight = CottageStyle(
    name: 'midnight',
    door: Color(0xFF2F3C4E),
    seam: Color(0xFF151C26),
    metal: Color(0xFF15181D),
    handle: Color(0xFFB8914E),
    planks: 4,
    grade: ColorFilter.matrix(<double>[
      .86, 0, 0, 0, 4, //
      0, .92, 0, 0, 8, //
      0, 0, 1.02, 0, 18, //
      0, 0, 0, 1, 0,
    ]),
    edgeLight: .5,
  );
}

/// The boy's home: the baked cottage silhouette with its lamp lit inside.
///
/// The art has its windows and doorway cut out (see the bake config), and
/// this draws what shows through them: a warm lamp-lit room and later his
/// mother in the doorway. The door is a hinge simulated in one dimension
/// (an angle, its speed, a stop at each end that it bounces off) and drawn
/// in perspective, because it swings out towards the camera.
///
/// The cottage sits in the play plane but a breath of fog lighter than the
/// boy, so his silhouette reads against its wall.
class Cottage extends Component {
  Cottage({
    required this.centreX,
    required this.groundY,
    this.height = 8.6,
    this.style = CottageStyle.midnight,
  }) : super(priority: -6);

  final CottageStyle style;

  static const String art = 'part1/ch1_cottage_v2.png';

  /// The art's size in pixels, inside the transparent border the bake adds.
  static const double artWidth = 1587, artHeight = 991, artPad = 0;

  /// The art's width over its height, border included.
  static const double aspect =
      (artWidth + artPad * 2) / (artHeight + artPad * 2);

  /// Openings, as fractions of the art (left, top, right, bottom); they
  /// match the cut rectangles in `tools/part1_bake.json`.
  static const Rect doorFraction = Rect.fromLTRB(0.299, 0.704, 0.402, 0.965);
  static const List<Rect> windowFractions = [
    Rect.fromLTRB(0.252, 0.398, 0.319, 0.52),
    Rect.fromLTRB(0.503, 0.701, 0.568, 0.82),
    Rect.fromLTRB(0.628, 0.701, 0.694, 0.82),
  ];

  final double centreX, groundY, height;
  double get width => height * aspect;

  /// The art's bottom: sunk so the doorstep is level with the ground.
  double get baseY =>
      groundY +
      (1 -
              (doorFraction.bottom * artHeight + artPad) /
                  (artHeight + artPad * 2)) *
          height;
  Rect get bounds => Rect.fromLTRB(
    centreX - width / 2,
    baseY - height,
    centreX + width / 2,
    baseY,
  );

  /// [f] in fractions of the art (without its border) to world metres.
  Rect toWorld(Rect f) {
    final Rect b = bounds;
    double fx(double v) =>
        (v * artWidth + artPad) / (artWidth + artPad * 2) * b.width;
    double fy(double v) =>
        (v * artHeight + artPad) / (artHeight + artPad * 2) * b.height;
    return Rect.fromLTRB(
      b.left + fx(f.left),
      b.top + fy(f.top),
      b.left + fx(f.right),
      b.top + fy(f.bottom),
    );
  }

  Rect get door => toWorld(doorFraction);
  late final List<Rect> windows = [for (final f in windowFractions) toWorld(f)];

  /// How bright the lamp is, 0 (out) to 1.
  double lamp = 1;

  /// The door: its angle (0 shut, about 1.95 thrown wide, swung out
  /// towards the camera), its angular speed, and whether something is
  /// pulling it shut.
  double doorAngle = 0;
  double doorSpeed = 0;
  bool closing = false;
  static const double doorMax = 1.95;
  int doorSlams = 0;

  final Mother mother = Mother();

  double _time = 0;
  Image? _art;
  CameraComponent? _camera;
  final Paint _paint = Paint();
  late final Paint _image = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = style.grade;

  /// Throws the door open, as from a running push.
  void burstOpen() {
    closing = false;
    doorSpeed = 12;
  }

  /// Lets the door swing shut, pulled by its own weight on a leaning frame.
  void swingShut() => closing = true;

  @override
  Future<void> onLoad() async {
    await mother.load();
    final game = findGame();
    if (game is FlameGame) _camera = game.camera;
    try {
      _art = await Flame.images.load(art);
    } catch (_) {}
  }

  @override
  void update(double dt) {
    _time += dt;
    // The hinge: stiff old hinges, a pull towards shut when closing, and
    // the frame and the wall as stops it bounces a little off.
    double torque = -doorSpeed * 3.0;
    if (closing) torque -= 9 * math.max(0.25, math.sin(doorAngle));
    doorSpeed += torque * dt;
    doorAngle += doorSpeed * dt;
    if (doorAngle > doorMax) {
      doorAngle = doorMax;
      doorSpeed = -doorSpeed.abs() * 0.15;
    } else if (doorAngle < 0) {
      if (doorSpeed < -1.2) doorSlams++;
      doorAngle = 0;
      doorSpeed = doorSpeed.abs() * 0.22;
      if (doorSpeed < 0.25) doorSpeed = 0;
    }
    mother.update(dt);
  }

  /// The lamp as it flickers now.
  double get _flame =>
      lamp *
      style.glow *
      (0.9 +
          0.06 * math.sin(_time * 7.3) * math.sin(_time * 2.1 + 0.6) +
          0.04 * math.sin(_time * 17.9));

  @override
  void render(Canvas canvas) {
    final Rect b = bounds;
    final Rect? view = _camera?.visibleWorldRect;
    if (view != null && !view.inflate(2).overlaps(b)) return;
    final double flame = _flame;

    // 1. The lit rooms behind the openings.
    for (final w in [...windows, door]) {
      _room(canvas, w, flame);
    }
    _interior(canvas, door, flame);
    // The lamp itself, on the sill of the right window.
    _lampOnSill(canvas, windows[2], flame);

    // 2. Preserve the cottage artwork's original monochrome shading.
    final Image? art = _art;
    if (art != null) {
      canvas.drawImageRect(
        art,
        Rect.fromLTWH(0, 0, art.width.toDouble(), art.height.toDouble()),
        b,
        _image,
      );
    }

    // 4. His mother in the doorway, in front of the light.
    mother.render(canvas, door);

    // 5. The door, swung out towards us.
    _door(canvas);

    // 6. Light bleeding out of the openings into the dusk.
    for (final w in windows) {
      _halo(canvas, w.center, 1.3, 0.16 * flame);
    }
    final double open = (math.sin(doorAngle.clamp(0, math.pi / 2))).toDouble();
    _halo(canvas, door.center, 1.6, 0.2 * flame * open);
  }

  void _room(Canvas canvas, Rect r, double flame) {
    final Rect fill = r.inflate(0.01);
    // Opaque: a shader paints at the paint colour's opacity.
    _paint.color = const Color(0xFFFFFFFF);
    _paint.shader = Gradient.radial(
      Offset(r.center.dx + r.width * 0.2, r.top + r.height * 0.35),
      math.max(r.width, r.height) * 0.9,
      [
        Color.lerp(
          const Color(0xFF3A2410),
          const Color(0xFFF4C27A),
          0.25 + 0.75 * flame,
        )!,
        Color.lerp(
          const Color(0xFF1A0F06),
          Palette.lampAmber,
          0.2 + 0.7 * flame,
        )!,
        Color.lerp(const Color(0xFF080503), const Color(0xFF5A3612), flame)!,
      ],
      const [0.0, 0.55, 1.0],
    );
    canvas.drawRect(fill, _paint);
    _paint.shader = null;
  }

  /// The room through the doorway, out of focus: the back of a chair and
  /// the edge of the table, darker shapes in the lamplight.
  void _interior(Canvas canvas, Rect d, double flame) {
    canvas.save();
    canvas.clipRect(d);
    _paint.color = Color.lerp(
      const Color(0xFF1C1006),
      const Color(0xFF7A4A18),
      0.35 * flame,
    )!;
    final double floor = d.bottom;
    // The table's far edge and a leg.
    canvas.drawRect(
      Rect.fromLTRB(
        d.left + d.width * 0.55,
        floor - 0.72,
        d.right,
        floor - 0.66,
      ),
      _paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(d.right - 0.08, floor - 0.66, d.right - 0.05, floor),
      _paint,
    );
    // A chair pushed back, its back slats.
    final double cx = d.left + d.width * 0.28;
    canvas.drawRect(
      Rect.fromLTRB(cx - 0.16, floor - 0.45, cx + 0.1, floor - 0.41),
      _paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cx - 0.16, floor - 0.95, cx - 0.13, floor),
      _paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cx + 0.07, floor - 0.41, cx + 0.1, floor),
      _paint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cx - 0.16, floor - 0.9, cx - 0.03, floor - 0.86),
      _paint,
    );
    canvas.restore();
  }

  void _lampOnSill(Canvas canvas, Rect w, double flame) {
    final double x = w.left + w.width * 0.3;
    final double sill = w.bottom;
    _paint.color = const Color(0xFF0A0603);
    // Base, glass chimney and handle, a few centimetres tall at this size.
    canvas.drawPath(
      Path()
        ..moveTo(x - 0.06, sill)
        ..lineTo(x - 0.04, sill - 0.04)
        ..lineTo(x - 0.015, sill - 0.05)
        ..lineTo(x - 0.03, sill - 0.13)
        ..lineTo(x + 0.03, sill - 0.13)
        ..lineTo(x + 0.015, sill - 0.05)
        ..lineTo(x + 0.04, sill - 0.04)
        ..lineTo(x + 0.06, sill)
        ..close(),
      _paint,
    );
    // Opaque: a shader paints at the paint colour's opacity.
    _paint.color = const Color(0xFFFFFFFF);
    _paint.shader = Gradient.radial(
      Offset(x, sill - 0.085),
      0.07,
      [
        Color.fromRGBO(255, 244, 214, flame),
        Color.fromRGBO(255, 190, 90, 0.6 * flame),
        const Color(0x00FF9A30),
      ],
      const [0, 0.4, 1],
    );
    canvas.drawCircle(Offset(x, sill - 0.085), 0.07, _paint);
    _paint.shader = null;
  }

  void _door(Canvas canvas) {
    final Rect d = door;
    final double c = math.cos(doorAngle), sn = math.sin(doorAngle);
    // The free edge comes towards the camera as it opens, so it looks a
    // little taller, and the panel narrows to its edge at a right angle.
    final double grow = 1 + 0.1 * sn;
    final double hx = d.left;
    final double fx = hx + d.width * c;
    final double mid = d.center.dy;
    final double half = d.height / 2;
    // A point on the panel: u from hinge (0) to free edge (1), v from top
    // (0) to bottom (1).
    Offset at(double u, double v) {
      final double top = d.top + (mid - half * grow - d.top) * u;
      final double bottom = d.bottom + (mid + half * grow - d.bottom) * u;
      return Offset(hx + (fx - hx) * u, top + (bottom - top) * v);
    }

    Path quad(double u0, double v0, double u1, double v1) => Path()
      ..moveTo(at(u0, v0).dx, at(u0, v0).dy)
      ..lineTo(at(u1, v0).dx, at(u1, v0).dy)
      ..lineTo(at(u1, v1).dx, at(u1, v1).dy)
      ..lineTo(at(u0, v1).dx, at(u0, v1).dy)
      ..close();

    _paint.color = style.door;
    canvas.drawPath(quad(0, 0, 1, 1), _paint);
    if (style.planks > 0 && (fx - hx).abs() > .02) {
      // Weathering: lighter near the top, darker at the foot.
      _paint.color = const Color(0xFFFFFFFF);
      _paint.shader = Gradient.linear(
        at(.5, 0),
        at(.5, 1),
        [
          const Color(0x1FFFFFFF),
          const Color(0x00000000),
          const Color(0x33000000),
        ],
        const [0, .45, 1],
      );
      canvas.drawPath(quad(0, 0, 1, 1), _paint);
      _paint.shader = null;
      // The seams between the planks, and a faint grain inside each.
      final double seam = .018;
      for (var i = 1; i < style.planks; i++) {
        final double u = i / style.planks;
        _paint.color = style.seam;
        canvas.drawPath(quad(u - seam / 2, 0, u + seam / 2, 1), _paint);
      }
      _paint.color = style.seam.withValues(alpha: .35);
      for (var i = 0; i < style.planks; i++) {
        final double u = (i + .5) / style.planks;
        canvas.drawPath(quad(u - .003, .08, u + .003, .9), _paint);
      }
      // Two iron straps from the hinge, each ending in a rounded tip.
      for (final v in const [.2, .78]) {
        _paint.color = style.metal;
        canvas.drawPath(quad(0, v - .022, .72, v + .022), _paint);
        canvas.drawCircle(at(.72, v), d.height * .03, _paint);
        // Nail heads along it.
        _paint.color = style.handle.withValues(alpha: .7);
        for (final u in const [.12, .36, .6]) {
          canvas.drawCircle(at(u, v), d.height * .008, _paint);
        }
      }
      // The ring pull by the free edge.
      final Offset ring = at(.84, .52);
      _paint
        ..color = style.handle
        ..style = PaintingStyle.stroke
        ..strokeWidth = d.height * .012;
      canvas.drawCircle(ring.translate(0, d.height * .03), d.height * .034, _paint);
      _paint.style = PaintingStyle.fill;
      canvas.drawCircle(ring, d.height * .014, _paint);
    }
    // Light round the edges of a shut door.
    if (doorAngle < 0.05) {
      _paint.color = Palette.lampAmber.withValues(
        alpha: (style.edgeLight * _flame).clamp(0.0, 1.0),
      );
      canvas.drawRect(
        Rect.fromLTRB(d.right - 0.012, d.top + 0.02, d.right, d.bottom),
        _paint,
      );
      canvas.drawRect(
        Rect.fromLTRB(
          d.left + 0.03,
          d.bottom - 0.012,
          d.right - 0.02,
          d.bottom,
        ),
        _paint,
      );
    }
  }

  void _halo(Canvas canvas, Offset at, double radius, double alpha) {
    if (alpha <= 0.002) return;
    // Opaque: a shader paints at the paint colour's opacity.
    _paint.color = const Color(0xFFFFFFFF);
    _paint.shader = Gradient.radial(
      at,
      radius,
      [
        Palette.lampAmber.withValues(alpha: alpha),
        Palette.lampAmber.withValues(alpha: alpha * 0.35),
        Palette.lampAmber.withValues(alpha: 0),
      ],
      const [0, 0.35, 1],
    );
    canvas.drawCircle(at, radius, _paint);
    _paint.shader = null;
  }
}

/// The lamplight that falls out of the open door onto the yard, drawn over
/// the ground.
class DoorLight extends Component {
  DoorLight(this.cottage) : super(priority: 3);
  final Cottage cottage;
  final Paint _paint = Paint();

  @override
  void render(Canvas canvas) {
    final double open = math.sin(cottage.doorAngle.clamp(0.0, math.pi / 2));
    final double alpha = 0.32 * open * cottage.lamp;
    if (alpha <= 0.003) return;
    final Rect d = cottage.door;
    final Offset step = Offset(d.center.dx + 0.2, d.bottom + 0.03);
    // Opaque: a shader paints at the paint colour's opacity.
    _paint.color = const Color(0xFFFFFFFF);
    _paint.shader = Gradient.radial(
      step,
      2.4,
      [
        Palette.lampAmber.withValues(alpha: alpha),
        Palette.lampAmber.withValues(alpha: alpha * 0.3),
        Palette.lampAmber.withValues(alpha: 0),
      ],
      const [0, 0.4, 1],
      TileMode.clamp,
      // Squashed flat: light lying on the ground.
      Matrix4Like.squash(step, 1, 0.12),
    );
    canvas.drawRect(
      Rect.fromCenter(center: step, width: 5, height: 0.7),
      _paint,
    );
    _paint.shader = null;
  }
}

/// Column-major 4×4 matrices for gradient transforms.
abstract final class Matrix4Like {
  /// Scales about [at] by [sx], [sy].
  static Float64List squash(Offset at, double sx, double sy) =>
      Float64List.fromList([
        sx, 0, 0, 0, //
        0, sy, 0, 0, //
        0, 0, 1, 0, //
        at.dx * (1 - sx), at.dy * (1 - sy), 0, 1,
      ]);
}
