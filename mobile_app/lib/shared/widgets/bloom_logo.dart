import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The Little Bloom logo: a mother holding her baby, with a sprout growing
/// from the baby (the child "blooming"). Original artwork drawn in code, so
/// it is sharp at any size and needs no image files or packages. The
/// launcher icons are made from this same drawing (tool/make_icons_test.dart).
class BloomLogo extends StatelessWidget {
  const BloomLogo({super.key, this.size = 96, this.withBackground = true});

  final double size;

  /// false = figures only (Android adaptive icon foreground).
  final bool withBackground;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'Little Bloom',
        child: CustomPaint(size: Size.square(size), painter: BloomLogoPainter(withBackground: withBackground)),
      );
}

class BloomLogoPainter extends CustomPainter {
  const BloomLogoPainter({this.withBackground = true, this.scale = 1});

  final bool withBackground;

  /// Shrinks the figures around the centre (adaptive icons keep the
  /// important part inside the middle 66 %).
  final double scale;

  // Colours of the app: lavender (mother), mint (PHM, growth), warm coral.
  static const background = Color(0xFFECE6FA);
  static const mother = Color(0xFF5E4E99);
  static const baby = Color(0xFFE58FAE);
  static const leaf = Color(0xFF3FA27A);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    if (withBackground) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.22)),
        Paint()..color = background,
      );
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-size.width / 2, -size.height / 2);
    Offset p(double x, double y) => Offset(x * s, y * s);

    // Mother: head, and shoulders/body with a flat base.
    final m = Paint()..color = mother;
    final gap = Paint()
      ..color = background // the adaptive icon's background is the same lavender
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.022;
    canvas.drawCircle(p(0.42, 0.27), s * 0.105, m);
    final body = Path()
      ..moveTo(p(0.17, 0.84).dx, p(0.17, 0.84).dy) // base hidden under her arm on the right
      ..cubicTo(p(0.17, 0.58).dx, p(0.17, 0.58).dy, p(0.26, 0.43).dx, p(0.26, 0.43).dy, p(0.42, 0.43).dx,
          p(0.42, 0.43).dy)
      ..cubicTo(p(0.58, 0.43).dx, p(0.58, 0.43).dy, p(0.67, 0.58).dx, p(0.67, 0.58).dy, p(0.62, 0.80).dx,
          p(0.62, 0.80).dy)
      ..lineTo(p(0.40, 0.84).dx, p(0.40, 0.84).dy)
      ..close();
    canvas.drawPath(body, m);

    // Baby: head and wrapped body, held against her (outlined so the two
    // shapes stay apart even at 48 px).
    final b = Paint()..color = baby;
    final head = Rect.fromCircle(center: p(0.66, 0.575), radius: s * 0.08);
    final wrap = RRect.fromRectAndRadius(Rect.fromLTRB(0.44 * s, 0.63 * s, 0.84 * s, 0.79 * s), Radius.circular(s * 0.075));
    canvas.drawOval(head, gap);
    canvas.drawRRect(wrap, gap);
    canvas.drawOval(head, b);
    canvas.drawRRect(wrap, b);

    // Her arm across the baby: the hug.
    final arm = RRect.fromRectAndRadius(Rect.fromLTRB(0.34 * s, 0.74 * s, 0.80 * s, 0.84 * s), Radius.circular(s * 0.05));
    canvas.drawRRect(arm, gap);
    canvas.drawRRect(arm, m);

    // Sprout above the baby: stem and two leaves.
    final g = Paint()..color = leaf;
    canvas.drawLine(p(0.68, 0.495), p(0.72, 0.355),
        Paint()
          ..color = leaf
          ..strokeWidth = s * 0.022
          ..strokeCap = StrokeCap.round);
    void leafAt(Offset c, double angle, double len) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawOval(Rect.fromCenter(center: Offset(len / 2, 0), width: len, height: len * 0.48), g);
      canvas.restore();
    }

    leafAt(p(0.72, 0.365), -math.pi * 0.85, s * 0.15);
    leafAt(p(0.72, 0.395), -math.pi * 0.22, s * 0.17);
    canvas.restore();
  }

  @override
  bool shouldRepaint(BloomLogoPainter old) => old.withBackground != withBackground || old.scale != scale;
}
