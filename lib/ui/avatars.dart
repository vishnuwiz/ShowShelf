import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'brand_mark.dart';

/// The profile pictures people pick from. All twelve are drawn in code, so they
/// are original, always sharp, and the choice is stored as just an index.
const avatarCount = 12;

enum _Eyes { dots, happy, sleepy, wide, wink }

enum _Mouth { smile, open, flat, small, grin }

enum _Extra { none, glasses, blush, headphones, cap, bow }

class _Spec {
  const _Spec(this.bg, this.ink, this.eyes, this.mouth, this.extra);
  final Color bg, ink;
  final _Eyes eyes;
  final _Mouth mouth;
  final _Extra extra;
}

const _lime = Color(0xFFC6FF4D);
const _lime2 = Color(0xFFA8E66B);
const _cream = Color(0xFFF2F4EA);
const _slate = Color(0xFF3A3F48);
const _ash = Color(0xFF202329);

final List<_Spec> _specs = [
  const _Spec(_lime, kCharcoal, _Eyes.dots, _Mouth.smile, _Extra.none),
  const _Spec(_ash, _lime, _Eyes.happy, _Mouth.open, _Extra.none),
  const _Spec(_cream, kCharcoal, _Eyes.wink, _Mouth.grin, _Extra.glasses),
  const _Spec(_slate, _lime, _Eyes.wide, _Mouth.small, _Extra.none),
  const _Spec(_lime2, kCharcoal, _Eyes.sleepy, _Mouth.smile, _Extra.headphones),
  const _Spec(Color(0xFF5E4A8A), _cream, _Eyes.dots, _Mouth.open, _Extra.blush),
  const _Spec(_ash, _lime, _Eyes.wink, _Mouth.smile, _Extra.cap),
  const _Spec(Color(0xFF2F6F5E), _cream, _Eyes.happy, _Mouth.grin, _Extra.none),
  const _Spec(_lime, kCharcoal, _Eyes.wide, _Mouth.flat, _Extra.glasses),
  const _Spec(Color(0xFF8A4A52), _cream, _Eyes.sleepy, _Mouth.small, _Extra.blush),
  const _Spec(_slate, _lime, _Eyes.dots, _Mouth.grin, _Extra.headphones),
  const _Spec(_cream, kCharcoal, _Eyes.happy, _Mouth.smile, _Extra.bow),
];

/// A rounded-square profile picture, in the style of a streaming profile picker.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.index, {super.key, this.size = 64, this.radius});
  final int index;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final i = index.clamp(0, avatarCount - 1);
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _AvatarPainter(_specs[i], radius ?? size * .24)),
    );
  }
}

/// A person's picture, or their initial on a plain tile while they have no profile.
class AvatarOrInitial extends StatelessWidget {
  const AvatarOrInitial({super.key, required this.avatar, required this.name, this.size = 44});
  final int? avatar;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (avatar != null) return ProfileAvatar(avatar!, size: size);
    final c = Ss.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(size * .24)),
      child: Text(name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(), style: ts(size * .4, w: FontWeight.w700)),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.s, this.radius);
  final _Spec s;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)), Paint()..color = s.bg);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));

    final stroke = Paint()
      ..color = s.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .045
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = s.ink;
    Offset p(double x, double y) => Offset(w * x, w * y);

    // Extras that sit behind or above the face.
    switch (s.extra) {
      case _Extra.headphones:
        canvas.drawArc(Rect.fromCenter(center: p(.5, .46), width: w * .8, height: w * .72), 3.3, 2.65, false, stroke..strokeWidth = w * .06);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p(.1, .5), width: w * .1, height: w * .22), Radius.circular(w * .04)), fill);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p(.9, .5), width: w * .1, height: w * .22), Radius.circular(w * .04)), fill);
        stroke.strokeWidth = w * .045;
      case _Extra.cap:
        canvas.drawArc(Rect.fromCenter(center: p(.5, .36), width: w * .62, height: w * .5), 3.14159, 3.14159, true, fill);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * .46, w * .34, w * .4, w * .07), Radius.circular(w * .035)), fill);
      case _Extra.bow:
        final path = Path()
          ..moveTo(w * .5, w * .2)
          ..lineTo(w * .36, w * .12)
          ..lineTo(w * .36, w * .28)
          ..close()
          ..moveTo(w * .5, w * .2)
          ..lineTo(w * .64, w * .12)
          ..lineTo(w * .64, w * .28)
          ..close();
        canvas.drawPath(path, fill);
        canvas.drawCircle(p(.5, .2), w * .04, fill);
      case _Extra.none || _Extra.glasses || _Extra.blush:
        break;
    }

    // Eyes.
    final ey = .44, lx = .35, rx = .65;
    switch (s.eyes) {
      case _Eyes.dots:
        canvas.drawCircle(p(lx, ey), w * .045, fill);
        canvas.drawCircle(p(rx, ey), w * .045, fill);
      case _Eyes.happy:
        for (final x in [lx, rx]) {
          canvas.drawArc(Rect.fromCenter(center: p(x, ey + .02), width: w * .13, height: w * .11), 3.14159, 3.14159, false, stroke);
        }
      case _Eyes.sleepy:
        for (final x in [lx, rx]) {
          canvas.drawLine(p(x - .06, ey), p(x + .06, ey), stroke);
        }
      case _Eyes.wide:
        for (final x in [lx, rx]) {
          canvas.drawCircle(p(x, ey), w * .075, Paint()..color = Colors.white);
          canvas.drawCircle(p(x, ey), w * .075, stroke..strokeWidth = w * .03);
          canvas.drawCircle(p(x + .01, ey), w * .03, fill);
        }
        stroke.strokeWidth = w * .045;
      case _Eyes.wink:
        canvas.drawCircle(p(lx, ey), w * .045, fill);
        canvas.drawArc(Rect.fromCenter(center: p(rx, ey + .02), width: w * .13, height: w * .11), 3.14159, 3.14159, false, stroke);
    }

    // Glasses and cheeks.
    if (s.extra == _Extra.glasses) {
      stroke.strokeWidth = w * .035;
      canvas.drawCircle(p(lx, ey), w * .1, stroke);
      canvas.drawCircle(p(rx, ey), w * .1, stroke);
      canvas.drawLine(p(lx + .1, ey), p(rx - .1, ey), stroke);
      stroke.strokeWidth = w * .045;
    }
    if (s.extra == _Extra.blush) {
      final b = Paint()..color = s.ink.withValues(alpha: .22);
      canvas.drawCircle(p(.24, .58), w * .06, b);
      canvas.drawCircle(p(.76, .58), w * .06, b);
    }

    // Mouth.
    switch (s.mouth) {
      case _Mouth.smile:
        canvas.drawArc(Rect.fromCenter(center: p(.5, .6), width: w * .3, height: w * .2), .3, 2.54, false, stroke);
      case _Mouth.open:
        canvas.drawArc(Rect.fromCenter(center: p(.5, .62), width: w * .26, height: w * .26), 0, 3.14159, true, fill);
      case _Mouth.flat:
        canvas.drawLine(p(.42, .66), p(.58, .66), stroke);
      case _Mouth.small:
        canvas.drawCircle(p(.5, .66), w * .04, stroke);
      case _Mouth.grin:
        canvas.drawArc(Rect.fromCenter(center: p(.5, .6), width: w * .38, height: w * .24), .15, 2.84, true, fill);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter old) => old.s != s || old.radius != radius;
}
