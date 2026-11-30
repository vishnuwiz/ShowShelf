import 'package:material_ui/material_ui.dart';

/// One avatar: tile colour, face colour and which eyes, mouth and extra it has.
typedef _Look = (Color bg, Color ink, int eyes, int mouth, int extra);

const _charcoal = Color(0xFF101114);
const _lime = Color(0xFFC6FF4D);
const _white = Color(0xFFFFFFFF);

// eyes: 0 dots, 1 tall ovals, 2 happy arcs, 3 wink
// mouth: 0 smile, 1 open grin, 2 small o, 3 lopsided smile
// extra: 0 none, 1 cheeks, 2 round glasses, 3 brows
const List<_Look> _looks = [
  (_lime, _charcoal, 1, 1, 0),
  (Color(0xFF202329), _lime, 0, 0, 2),
  (Color(0xFF2EC4B6), _charcoal, 2, 0, 1),
  (Color(0xFFFF6B5B), _charcoal, 1, 2, 3),
  (Color(0xFF8B5CF6), _white, 3, 3, 0),
  (Color(0xFFFFB020), _charcoal, 0, 1, 1),
  (Color(0xFF4CC9F0), _charcoal, 2, 3, 2),
  (Color(0xFFFF77C8), _charcoal, 1, 0, 1),
  (Color(0xFF1F6F43), _lime, 3, 1, 3),
  (Color(0xFF3A4150), _white, 1, 3, 2),
  (Color(0xFFFF8A3D), _charcoal, 0, 2, 0),
  (Color(0xFFEDEFE6), _charcoal, 2, 1, 3),
];

/// How many avatars there are to choose from.
int get avatarCount => _looks.length;

/// A profile picture: a rounded square with a simple face, painted in code.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.index, {super.key, this.size = 64, this.label});
  final int index;
  final double size;

  /// Read out by screen readers; null hides the picture from them.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final look = _looks[index % _looks.length];
    final pic = ClipRRect(
      borderRadius: BorderRadius.circular(size * .22),
      child: CustomPaint(size: Size.square(size), painter: _FacePainter(look)),
    );
    return label == null ? ExcludeSemantics(child: pic) : Semantics(image: true, label: label, child: pic);
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.look);
  final _Look look;

  @override
  void paint(Canvas canvas, Size size) {
    final (bg, ink, eyes, mouth, extra) = look;
    final u = size.width / 100; // draw on a 100 x 100 grid
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    // A soft light from the top left, like the poster art.
    canvas.drawCircle(
      Offset(20 * u, 10 * u),
      70 * u,
      Paint()
        ..shader = RadialGradient(colors: [_white.withValues(alpha: .18), _white.withValues(alpha: 0)]).createShader(
          Rect.fromCircle(center: Offset(20 * u, 10 * u), radius: 70 * u),
        ),
    );

    final fill = Paint()..color = ink;
    Paint stroke(double w) => Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * u
      ..strokeCap = StrokeCap.round;

    const ly = 42.0, lx = 34.0, rx = 66.0;

    switch (eyes) {
      case 0:
        canvas.drawCircle(Offset(lx * u, ly * u), 6 * u, fill);
        canvas.drawCircle(Offset(rx * u, ly * u), 6 * u, fill);
      case 1:
        for (final x in [lx, rx]) {
          canvas.drawOval(Rect.fromCenter(center: Offset(x * u, ly * u), width: 10 * u, height: 17 * u), fill);
        }
      case 2:
        for (final x in [lx, rx]) {
          canvas.drawArc(Rect.fromCenter(center: Offset(x * u, (ly + 3) * u), width: 15 * u, height: 12 * u), 3.3, 2.8, false, stroke(5));
        }
      default:
        canvas.drawOval(Rect.fromCenter(center: Offset(lx * u, ly * u), width: 10 * u, height: 16 * u), fill);
        canvas.drawLine(Offset((rx - 7) * u, ly * u), Offset((rx + 7) * u, ly * u), stroke(5));
    }

    switch (mouth) {
      case 0:
        canvas.drawArc(Rect.fromCenter(center: Offset(50 * u, 60 * u), width: 34 * u, height: 24 * u), .35, 2.44, false, stroke(5.5));
      case 1:
        canvas.drawPath(
          Path()
            ..moveTo(32 * u, 62 * u)
            ..quadraticBezierTo(50 * u, 88 * u, 68 * u, 62 * u)
            ..close(),
          fill,
        );
      case 2:
        canvas.drawOval(Rect.fromCenter(center: Offset(50 * u, 70 * u), width: 12 * u, height: 14 * u), stroke(5));
      default:
        canvas.drawPath(
          Path()
            ..moveTo(36 * u, 68 * u)
            ..quadraticBezierTo(52 * u, 76 * u, 66 * u, 63 * u),
          stroke(5.5),
        );
    }

    switch (extra) {
      case 1:
        final blush = Paint()..color = _white.withValues(alpha: .35);
        canvas.drawCircle(Offset(24 * u, 60 * u), 6 * u, blush);
        canvas.drawCircle(Offset(76 * u, 60 * u), 6 * u, blush);
      case 2:
        canvas.drawCircle(Offset(lx * u, ly * u), 13 * u, stroke(3.5));
        canvas.drawCircle(Offset(rx * u, ly * u), 13 * u, stroke(3.5));
        canvas.drawLine(Offset((lx + 13) * u, ly * u), Offset((rx - 13) * u, ly * u), stroke(3.5));
      case 3:
        canvas.drawLine(Offset((lx - 8) * u, (ly - 15) * u), Offset((lx + 7) * u, (ly - 18) * u), stroke(4.5));
        canvas.drawLine(Offset((rx - 7) * u, (ly - 18) * u), Offset((rx + 8) * u, (ly - 15) * u), stroke(4.5));
    }
  }

  @override
  bool shouldRepaint(_FacePainter o) => o.look != look;
}
