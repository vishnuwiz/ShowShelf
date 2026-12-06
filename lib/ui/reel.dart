import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A film reel: a ring with six round windows around a hub, drawn in the theme colours.
/// [turns] is how far it has rotated, in full turns.
class FilmReel extends StatelessWidget {
  const FilmReel({super.key, this.size = 40, this.turns = 0, this.color, this.hub});
  final double size, turns;
  final Color? color, hub;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _ReelPainter(turns, color ?? c.accentInk, hub ?? c.bg),
      ),
    );
  }
}

class _ReelPainter extends CustomPainter {
  _ReelPainter(this.turns, this.color, this.hub);
  final double turns;
  final Color color, hub;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final o = size.center(Offset.zero);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.rotate(turns * 2 * math.pi);
    final body = Paint()..color = color;
    final hole = Paint()..color = hub;
    canvas.drawCircle(Offset.zero, r * .96, body);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      canvas.drawCircle(Offset(math.cos(a), math.sin(a)) * r * .6, r * .2, hole);
    }
    canvas.drawCircle(Offset.zero, r * .2, hole);
    canvas.drawCircle(Offset.zero, r * .08, body);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReelPainter o) => o.turns != turns || o.color != color || o.hub != hub;
}

/// A reel that turns forever. Use it only while something is loading, as it keeps animating.
class SpinningReel extends StatefulWidget {
  const SpinningReel({super.key, this.size = 40, this.color});
  final double size;
  final Color? color;

  @override
  State<SpinningReel> createState() => _SpinningReelState();
}

class _SpinningReelState extends State<SpinningReel> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return FilmReel(size: widget.size, color: widget.color);
    return AnimatedBuilder(animation: _c, builder: (_, _) => FilmReel(size: widget.size, turns: _c.value, color: widget.color));
  }
}

/// A reel that spins up and eases to a stop each time [spin] changes (for a shuffle button).
/// It is still when nothing changes, so it never keeps the app animating.
class ReelButtonIcon extends StatelessWidget {
  const ReelButtonIcon({super.key, required this.spin, this.size = 22, this.color});
  final int spin;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return TweenAnimationBuilder<double>(
      key: ValueKey(spin),
      tween: Tween(begin: 0, end: still || spin == 0 ? 0 : 1.5),
      duration: still ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, t, _) => FilmReel(size: size, turns: t, color: color),
    );
  }
}

/// A loading state: a spinning reel with a line of text under it.
class ReelLoader extends StatelessWidget {
  const ReelLoader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Semantics(
      liveRegion: true,
      label: text,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SpinningReel(size: 26),
            const SizedBox(width: 10),
            Text(text, style: ts(13, w: FontWeight.w500, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

/// A band of film with sprocket holes along both edges. It slides in once when it appears and then
/// stays still, so it is decoration only and costs nothing while idle.
class FilmStrip extends StatelessWidget {
  const FilmStrip({super.key, this.height = 22});
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final still = MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: still ? 1 : 0, end: 1),
        duration: still ? Duration.zero : const Duration(milliseconds: 1400),
        curve: Curves.easeOutCubic,
        builder: (_, t, _) => SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(painter: _StripPainter(c.card, c.line, c.accentInk, (1 - t) * 40)),
        ),
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.film, this.hole, this.accent, this.shift);
  final Color film, hole, accent;
  final double shift;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = film);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 1.5), Paint()..color = accent.withValues(alpha: .5));
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1.5, size.width, 1.5), Paint()..color = accent.withValues(alpha: .5));
    final p = Paint()..color = hole;
    const step = 20.0, w = 9.0, h = 5.0;
    for (var x = -step + shift % step; x < size.width + step; x += step) {
      canvas.drawRRect(RRect.fromLTRBR(x, 4, x + w, 4 + h, const Radius.circular(1.5)), p);
      canvas.drawRRect(RRect.fromLTRBR(x, size.height - 4 - h, x + w, size.height - 4, const Radius.circular(1.5)), p);
    }
  }

  @override
  bool shouldRepaint(_StripPainter o) => o.shift != shift || o.film != film || o.hole != hole || o.accent != accent;
}
