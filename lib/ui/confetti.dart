import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A full-screen confetti burst: two cannons fire from the bottom corners,
/// then a light shower falls from the top. Plays once. Draws nothing when the
/// person has asked the system for reduced motion.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key, this.seed = 7});
  final int seed;

  static const duration = Duration(milliseconds: 3200);

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: ConfettiBurst.duration);
  late final List<_Piece> _pieces = _makePieces(widget.seed);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && !MediaQuery.of(context).disableAnimations) {
      _started = true;
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return const SizedBox.shrink();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ConfettiPainter(_pieces, _c),
          ),
        ),
      ),
    );
  }
}

const _palette = [
  Color(0xFFC6FF4D), // brand lime
  Color(0xFFF4F5EF),
  Color(0xFFFFC93C),
  Color(0xFFFF6B6B),
  Color(0xFF3DD6F5),
  Color(0xFF9B7BFF),
];

class _Piece {
  const _Piece({
    required this.x0,
    required this.y0,
    required this.vx,
    required this.vy,
    required this.delay,
    required this.size,
    required this.color,
    required this.shape,
    required this.spin,
    required this.rot0,
    required this.flip,
  });

  /// Start, as a fraction of the screen.
  final double x0, y0;

  /// Launch speed in px/s, scaled to the screen height.
  final double vx, vy;
  final double delay, size, spin, rot0, flip;
  final Color color;
  final int shape; // 0 rectangle, 1 circle, 2 strip
}

List<_Piece> _makePieces(int seed) {
  final r = math.Random(seed);
  double between(double a, double b) => a + (b - a) * r.nextDouble();
  Color pick() => _palette[r.nextInt(_palette.length)];
  final out = <_Piece>[];
  // Cannons: left and right, aimed up and inward.
  for (final left in const [true, false]) {
    for (var i = 0; i < 46; i++) {
      final angle = between(52, 84) * math.pi / 180;
      final speed = between(.55, 1.15); // x screen height per second
      out.add(
        _Piece(
          x0: left ? -.02 : 1.02,
          y0: 1.02,
          vx: (left ? 1 : -1) * math.cos(angle) * speed,
          vy: -math.sin(angle) * speed * 1.55,
          delay: between(0, .22),
          size: between(7, 13),
          color: pick(),
          shape: r.nextInt(3),
          spin: between(-9, 9),
          rot0: between(0, math.pi * 2),
          flip: between(5, 11),
        ),
      );
    }
  }
  // A light shower from the top.
  for (var i = 0; i < 38; i++) {
    out.add(
      _Piece(
        x0: between(.02, .98),
        y0: -.04,
        vx: between(-.08, .08),
        vy: between(.02, .14),
        delay: between(.35, 1.5),
        size: between(6, 11),
        color: pick(),
        shape: r.nextInt(3),
        spin: between(-7, 7),
        rot0: between(0, math.pi * 2),
        flip: between(4, 9),
      ),
    );
  }
  return out;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.anim) : super(repaint: anim);
  final List<_Piece> pieces;
  final Animation<double> anim;

  // Linear drag and gravity: pieces slow down, then drift down at a steady speed.
  static const _k = 1.7;
  static const _gravity = .52; // x screen height per s^2

  @override
  void paint(Canvas canvas, Size size) {
    final total = ConfettiBurst.duration.inMilliseconds / 1000;
    final now = anim.value * total;
    const vt = _gravity / _k; // terminal speed, x screen height per second
    final paint = Paint();
    for (final p in pieces) {
      final t = now - p.delay;
      if (t <= 0) continue;
      final e = (1 - math.exp(-_k * t)) / _k;
      final x = p.x0 * size.width + p.vx * size.height * e;
      final y = p.y0 * size.height + (vt * t + (p.vy - vt) * e) * size.height;
      if (y > size.height + 30 || y < -size.height) continue;
      final fade = ((total - now) / .5).clamp(0.0, 1.0);
      paint.color = p.color.withValues(alpha: fade);
      final flip = math.cos(t * p.flip).abs().clamp(.12, 1.0);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.rot0 + p.spin * t)
        ..scale(1, flip);
      switch (p.shape) {
        case 0:
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * .6), const Radius.circular(1.5)), paint);
        case 1:
          canvas.drawCircle(Offset.zero, p.size * .35, paint);
        default:
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size * 1.6, height: p.size * .28), const Radius.circular(1)), paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}
