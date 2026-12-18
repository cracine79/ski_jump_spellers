import 'dart:math';
import 'dart:ui';

import '../theme.dart';

/// Draws a chunky cartoon snowflake centred on [center], [radius] pixels
/// from the middle to the tip of an arm, turned by [angle] (radians).
///
/// [twinkle] (0–1) makes a little star sparkle at one arm's tip, and a
/// soft glow shine behind it. Used for the snowflakes on the slope, the
/// ones flying up to the counter, and the bonus bursts.
void paintSnowflake(
  Canvas canvas,
  Offset center,
  double radius, {
  double angle = 0,
  double twinkle = 0,
  double opacity = 1,
}) {
  if (radius <= 0.5 || opacity <= 0) return;
  final alpha = opacity.clamp(0.0, 1.0);

  // A soft glow behind, brighter as it twinkles: two see-through circles.
  // (Not a blur: blurs are slow to draw, and a hit can put dozens of
  // snowflakes on screen at once.)
  final glow = alpha * (0.25 + 0.2 * twinkle);
  canvas.drawCircle(
    center,
    radius * 1.3,
    Paint()..color = Palette.snowHighlight.withValues(alpha: glow * 0.6),
  );
  canvas.drawCircle(
    center,
    radius * 1.1,
    Paint()..color = Palette.snowHighlight.withValues(alpha: glow),
  );

  // Six arms, each with a pair of little branches, as one path.
  final arms = Path();
  for (var k = 0; k < 6; k++) {
    final a = angle + k * pi / 3;
    Offset at(double r, double turn) =>
        center + Offset(cos(a + turn), sin(a + turn)) * r;
    arms
      ..moveTo(center.dx, center.dy)
      ..lineTo(at(radius * 0.92, 0).dx, at(radius * 0.92, 0).dy);
    // Branches: a "V" a little over halfway out.
    final joint = center + Offset(cos(a), sin(a)) * radius * 0.52;
    for (final side in [-1.0, 1.0]) {
      final tip =
          joint +
          Offset(cos(a + side * 0.8), sin(a + side * 0.8)) * radius * 0.32;
      arms
        ..moveTo(joint.dx, joint.dy)
        ..lineTo(tip.dx, tip.dy);
    }
  }

  Paint stroke(Color color, double width) => Paint()
    ..color = color.withValues(alpha: alpha)
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // Thick ink outline first, then the icy blue arms on top, then a thin
  // white shine down the middle of each arm.
  canvas.drawPath(arms, stroke(Palette.ink, radius * 0.36));
  canvas.drawPath(arms, stroke(Palette.sky, radius * 0.2));
  canvas.drawPath(arms, stroke(Palette.skyLight, radius * 0.08));

  // A chunky hexagon in the middle.
  final hex = Path();
  for (var k = 0; k < 6; k++) {
    final a = angle + pi / 6 + k * pi / 3;
    final p = center + Offset(cos(a), sin(a)) * radius * 0.3;
    k == 0 ? hex.moveTo(p.dx, p.dy) : hex.lineTo(p.dx, p.dy);
  }
  hex.close();
  canvas.drawPath(
    hex,
    Paint()..color = Palette.snowHighlight.withValues(alpha: alpha),
  );
  canvas.drawPath(hex, stroke(Palette.ink, max(1.0, radius * 0.1)));

  // The twinkle: a four-pointed star at the tip of the top arm.
  if (twinkle > 0.05) {
    final tip =
        center + Offset(cos(angle - pi / 2), sin(angle - pi / 2)) * radius;
    paintSparkle(canvas, tip, radius * 0.45 * twinkle, opacity: alpha);
  }
}

/// A four-pointed star, for twinkles and sparkle bursts.
void paintSparkle(
  Canvas canvas,
  Offset center,
  double size, {
  double opacity = 1,
  Color color = Palette.snowHighlight,
}) {
  if (size <= 0.3 || opacity <= 0) return;
  final s = size, w = size * 0.28;
  final star = Path()
    ..moveTo(center.dx, center.dy - s)
    ..quadraticBezierTo(
      center.dx + w * 0.3,
      center.dy - w * 0.3,
      center.dx + s,
      center.dy,
    )
    ..quadraticBezierTo(
      center.dx + w * 0.3,
      center.dy + w * 0.3,
      center.dx,
      center.dy + s,
    )
    ..quadraticBezierTo(
      center.dx - w * 0.3,
      center.dy + w * 0.3,
      center.dx - s,
      center.dy,
    )
    ..quadraticBezierTo(
      center.dx - w * 0.3,
      center.dy - w * 0.3,
      center.dx,
      center.dy - s,
    )
    ..close();
  final alpha = opacity.clamp(0.0, 1.0);
  canvas.drawPath(
    star,
    Paint()
      ..color = Palette.ink.withValues(alpha: alpha * 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1.0, size * 0.22)
      ..strokeJoin = StrokeJoin.round,
  );
  canvas.drawPath(star, Paint()..color = color.withValues(alpha: alpha));
}
