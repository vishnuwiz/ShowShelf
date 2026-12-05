import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A small film reel that turns while [spinning] is true. Stands still when the
/// system asks for reduced motion.
class ReelSpinner extends StatefulWidget {
  const ReelSpinner({super.key, this.size = 24, this.color, this.spinning = true});
  final double size;
  final Color? color;
  final bool spinning;

  @override
  State<ReelSpinner> createState() => _ReelSpinnerState();
}

class _ReelSpinnerState extends State<ReelSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  void _sync() {
    if (widget.spinning && !MediaQuery.of(context).disableAnimations) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ReelSpinner old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.color ?? Ss.of(context).accentInk;
    return ExcludeSemantics(
      child: RotationTransition(
        turns: _c,
        child: CustomPaint(size: Size.square(widget.size), painter: _ReelPainter(col)),
      ),
    );
  }
}

class _ReelPainter extends CustomPainter {
  _ReelPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final o = size.center(Offset.zero);
    canvas.drawCircle(
      o,
      r - r * .09,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .16
        ..color = color,
    );
    final fill = Paint()..color = color;
    for (var i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5 - math.pi / 2;
      canvas.drawCircle(o + Offset(math.cos(a), math.sin(a)) * (r * .55), r * .17, fill);
    }
    canvas.drawCircle(o, r * .13, fill);
  }

  @override
  bool shouldRepaint(_ReelPainter old) => old.color != color;
}

/// A strip of film with sprocket holes that unrolls from the left once, then rests.
class FilmStrip extends StatefulWidget {
  const FilmStrip({super.key, this.height = 20});
  final double height;

  @override
  State<FilmStrip> createState() => _FilmStripState();
}

class _FilmStripState extends State<FilmStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.of(context).disableAnimations ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            size: Size(double.infinity, widget.height),
            painter: _StripPainter(kEase.transform(_c.value), band: c.card, edge: c.line, hole: c.bg, frame: c.accentInk),
          ),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.t, {required this.band, required this.edge, required this.hole, required this.frame});
  final double t;
  final Color band, edge, hole, frame;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * t;
    if (w <= 0) return;
    final rect = RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, w, size.height), const Radius.circular(5));
    canvas
      ..drawRRect(rect, Paint()..color = band)
      ..drawRRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = edge,
      )
      ..save()
      ..clipRRect(rect);
    final h = size.height;
    final holeW = h * .22, holeH = h * .2, step = h * .62;
    final paint = Paint()..color = hole;
    for (var x = step / 2; x < w; x += step) {
      canvas
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, h * .1, holeW, holeH), const Radius.circular(1.5)), paint)
        ..drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, h * .7, holeW, holeH), const Radius.circular(1.5)), paint);
    }
    // One lit frame near the leading edge, like the frame in the gate.
    final lit = Paint()..color = frame.withValues(alpha: .85);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH((w - h * 1.1).clamp(0, w), h * .36, h * .8, h * .28), const Radius.circular(2)), lit);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StripPainter o) => o.t != t || o.band != band || o.hole != hole || o.frame != frame;
}
