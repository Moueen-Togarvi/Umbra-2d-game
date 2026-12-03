import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../chapters/chapters.dart';
import '../config/palette.dart';
import '../game/umbra_game.dart';
import '../chapters/chapter.dart';
import '../story/chapter_director.dart';
import 'main_menu_choice.dart';
import 'menu_frame_painter.dart';

/// A quiet pause between chapters, using the same type and brush mark as the
/// title and pause menus.
class ChapterCompleteScreen extends StatefulWidget {
  const ChapterCompleteScreen({super.key, required this.game});

  final UmbraGame game;

  @override
  State<ChapterCompleteScreen> createState() => _ChapterCompleteScreenState();
}

class _ChapterCompleteScreenState extends State<ChapterCompleteScreen>
    with TickerProviderStateMixin {
  int _selection = 0;
  bool _leaving = false;
  late final AnimationController _confetti = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2300),
  )..forward();

  /// The stars light one after another.
  late final AnimationController _stars = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();

  /// Left alone, the next chapter starts by itself after a few seconds.
  /// Any touch or key stops the count, and the choices wait as before.
  static const autoContinueSeconds = 8;
  late final AnimationController _auto =
      AnimationController(
        vsync: this,
        duration: const Duration(seconds: autoContinueSeconds),
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_leaving && mounted) {
          _leaving = true;
          widget.game.director?.nextChapter();
        }
      });
  bool _autoStopped = false;

  @override
  void initState() {
    super.initState();
    final director = widget.game.director;
    if (director != null && director.index + 1 < Chapters.all.length) {
      _auto.forward();
    } else {
      _autoStopped = true;
    }
  }

  void _stopAuto() {
    if (_autoStopped) return;
    _auto.stop();
    setState(() => _autoStopped = true);
  }

  @override
  void dispose() {
    _auto.dispose();
    _stars.dispose();
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final director = widget.game.director!;
    final chapter = Chapters.all[director.index];
    final hasNext = director.index + 1 < Chapters.all.length;
    final size = MediaQuery.sizeOf(context);
    final unit = size.shortestSide / 100;
    final number = (director.index + 1).toString().padLeft(2, '0');
    final actions = <(String, VoidCallback)>[
      (hasNext ? 'Next chapter' : 'View ending', director.nextChapter),
      ('Restart', director.restartChapter),
      (
        'Main menu',
        () {
          if (_leaving) return;
          setState(() => _leaving = true);
          director.completedToTitle();
        },
      ),
    ];

    // The same frame, type and ornamental choices as the main and pause
    // menus, over the finished chapter.
    final content = Material(
      type: MaterialType.transparency,
      child: Stack(
        fit: StackFit.expand,
        children: [
          BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
            child: const ColoredBox(color: Color(0x66080A0B)),
          ),
          if (!MediaQuery.disableAnimationsOf(context))
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _confetti,
                  builder: (context, _) =>
                      CustomPaint(painter: _ConfettiPainter(_confetti.value)),
                ),
              ),
            ),
          const Positioned.fill(
            child: CustomPaint(painter: MenuFramePainter()),
          ),
          SafeArea(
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
                    children: [
                      Text(
                        'CHAPTER $number COMPLETE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cinzel',
                          fontSize: (unit * 4.4).clamp(20, 36),
                          fontWeight: FontWeight.w400,
                          letterSpacing: (unit * .9).clamp(3, 8),
                          color: Palette.brandInk,
                          shadows: const [
                            Shadow(color: Color(0x99000000), blurRadius: 12),
                          ],
                        ),
                      ),
                      SizedBox(height: unit * .5),
                      Text(
                        chapter.title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cormorant',
                          fontStyle: FontStyle.italic,
                          fontSize: (unit * 3.3).clamp(15, 22),
                          color: Palette.brandInk.withValues(alpha: .82),
                          shadows: const [
                            Shadow(color: Color(0x99000000), blurRadius: 8),
                          ],
                        ),
                      ),
                      if (director.lastResult case final result?) ...[
                        SizedBox(height: unit * 2),
                        _Results(
                          result: result,
                          unit: unit,
                          reveal: MediaQuery.disableAnimationsOf(context)
                              ? const AlwaysStoppedAnimation(1.0)
                              : _stars,
                        ),
                      ],
                      if (!_autoStopped)
                        Padding(
                          padding: EdgeInsets.only(top: unit * 1.2),
                          child: AnimatedBuilder(
                            animation: _auto,
                            builder: (context, _) => Text(
                              'Next chapter in '
                              '${(autoContinueSeconds * (1 - _auto.value)).ceil()}',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cormorant',
                                fontStyle: FontStyle.italic,
                                fontSize: (unit * 2.4).clamp(13, 18),
                                color: Palette.brandInk.withValues(alpha: .62),
                              ),
                            ),
                          ),
                        ),
                      SizedBox(height: (unit * 1.8).clamp(10, 20)),
                      for (final (i, action) in actions.indexed)
                        MainMenuChoice(
                          label: action.$1,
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
                          onTap: _leaving ? null : action.$2,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: size.height * .075,
            child: IgnorePointer(
              child: Text(
                'UMBRA · CHAPTER $number',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Cinzel',
                  fontSize: (unit * 1.4).clamp(8, 11),
                  letterSpacing: 1,
                  color: Palette.brandInk.withValues(alpha: .92),
                  shadows: const [
                    Shadow(color: Color(0xCC000000), blurRadius: 6),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return Listener(
      onPointerDown: (_) => _stopAuto(),
      child: Focus(
        onKeyEvent: (_, _) {
          _stopAuto();
          return KeyEventResult.ignored;
        },
        child: content,
      ),
    );
  }
}

/// One short shower of fog-white and lamp-amber paper flecks.
class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeOutCubic.transform(progress);
    final opacity = (1 - progress * progress).clamp(0.0, 1.0);
    for (var i = 0; i < 36; i++) {
      final a = ((i * 73) % 101) / 101.0;
      final b = ((i * 47 + 19) % 97) / 97.0;
      final x =
          size.width * (.14 + .72 * a) + math.sin(progress * 5 + i * 1.7) * 12;
      final y = size.height * (.04 + .15 * b + .53 * t);
      final paint = Paint()
        ..color = (i % 4 == 0 ? Palette.lampAmber : Palette.brandInk)
            .withValues(alpha: opacity * (i % 4 == 0 ? .78 : .52));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * (i.isEven ? 3 : -3) + a * math.pi);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: 3, height: 6),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Three stars, lit one after another, and how the chapter went: time,
/// deaths and fireflies, in the brand's italic.
class _Results extends StatelessWidget {
  const _Results({
    required this.result,
    required this.unit,
    required this.reveal,
  });

  final ChapterResult result;
  final double unit;
  final Animation<double> reveal;

  @override
  Widget build(BuildContext context) {
    final minutes = result.seconds ~/ 60;
    final seconds = (result.seconds % 60).floor().toString().padLeft(2, '0');
    final size = (unit * 6.5).clamp(30.0, 52.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: reveal,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: size * .14),
                  child: CustomPaint(
                    key: ValueKey('result-star-$i'),
                    size: Size.square(i == 1 ? size * 1.2 : size),
                    painter: _StarPainter(
                      lit: i < result.stars
                          ? ((reveal.value * 3 - i).clamp(0.0, 1.0))
                          : 0,
                    ),
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: unit * 1.6),
        Text(
          '$minutes:$seconds   ·   '
          '${result.deaths} ${result.deaths == 1 ? 'death' : 'deaths'}   ·   '
          '${result.fireflies} / ${Chapter.fireflyCount} fireflies',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cormorant',
            fontStyle: FontStyle.italic,
            fontSize: (unit * 3).clamp(15, 22),
            color: Palette.brandInk.withValues(alpha: .85),
          ),
        ),
      ],
    );
  }
}

/// A five-pointed star: an amber one filling in as [lit] goes to 1 over a
/// faint outline.
class _StarPainter extends CustomPainter {
  const _StarPainter({required this.lit});
  final double lit;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5;
      final d = i.isEven ? r : r * .45;
      final p = c + Offset(math.cos(a) * d, math.sin(a) * d);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = Palette.brandInk.withValues(alpha: .35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    if (lit <= 0) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(.6 + .4 * Curves.easeOutBack.transform(lit));
    canvas.translate(-c.dx, -c.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = Palette.lampAmber.withValues(alpha: lit)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      path,
      Paint()..color = Palette.lampAmber.withValues(alpha: lit),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StarPainter old) => old.lit != lit;
}
