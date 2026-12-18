import 'dart:math';
import 'dart:ui';

/// The one place where Ski Jump Spellers' look is defined.
///
/// Every colour in the game and menus comes from [Palette], and every
/// outline and rounded shape is drawn with [GameStyle]. To restyle the
/// whole game, change the values here.
abstract final class Palette {
  // ── Sky ──────────────────────────────────────────────────────
  /// Main bright sky blue.
  static const sky = Color(0xFF4FC3F7);

  /// Pale sky near the horizon and for soft backgrounds.
  static const skyLight = Color(0xFFB8E6FB);

  /// Deeper blue for accents on sky-coloured things.
  static const skyDeep = Color(0xFF1E88E5);

  // ── Sunset accents ───────────────────────────────────────────
  static const sunsetPeach = Color(0xFFFFC09F);
  static const sunsetPink = Color(0xFFFF8FB8);
  static const sunsetLilac = Color(0xFFCDB4F6);
  static const sunsetPurple = Color(0xFF8E7CE6);

  // ── Warm: skier, signs, buttons ──────────────────────────────
  static const red = Color(0xFFF2545B);
  static const yellow = Color(0xFFFFD23F);
  static const orange = Color(0xFFFF9F43);

  // ── Snow (never plain white: always a touch of blue) ─────────
  /// The brightest sparkle and highlight on snow.
  static const snowHighlight = Color(0xFFFFFFFF);

  /// Main snow colour for the groomed run.
  static const snow = Color(0xFFF1F7FF);

  /// Snow in gentle shade: the untouched snow beside the run.
  static const snowShade = Color(0xFFDCE8FA);

  /// Shadows on snow. Lavender rather than grey: in picture books (and at
  /// sunset) shadows on snow look purple-blue, which keeps things cheerful.
  static const snowShadow = Color(0xFFC5CDF2);

  // ── Nature ───────────────────────────────────────────────────
  static const pineLight = Color(0xFF5FD394);
  static const pine = Color(0xFF3CB97A);
  static const pineDark = Color(0xFF23936A);
  static const trunk = Color(0xFFA0673F);

  /// Rocks: lavender-grey so they sit with the snow shadows.
  static const rock = Color(0xFF9C98C2);
  static const rockDark = Color(0xFF7A76A6);

  /// The skier's hair (and skin uses [sunsetPeach]).
  static const hair = Color(0xFF8A5236);

  /// Cabin logs.
  static const wood = Color(0xFFC07A4C);
  static const woodDark = Color(0xFF94573A);

  // ── Ink: outlines and text ───────────────────────────────────
  /// Deep navy-purple used instead of black for outlines and text.
  static const ink = Color(0xFF2F2B5C);

  /// Ink at half strength, for gentle outlines on snow shapes.
  static const inkSoft = Color(0x802F2B5C);
}

/// Shared drawing rules: thick, rounded, soft outlines like a picture book.
abstract final class GameStyle {
  /// Outline thickness in screen pixels, whatever the object's size.
  static const double outline = 3.0;

  /// Thinner, lighter outline for snow shapes (moguls, banks).
  static const double softOutline = 2.5;

  // Reused paints, so we don't create new ones every frame.
  static final Paint _fill = Paint()..isAntiAlias = true;
  static final Paint _stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  // Note: [fill] and [stroke] each hand back ONE shared Paint, changed on
  // every call. Use the result straight away; don't keep two at once
  // (the second call would change the first).

  /// A fill paint in [color].
  static Paint fill(Color color) => _fill..color = color;

  /// An outline paint.
  ///
  /// [scale] is how much the canvas has been scaled up. The stroke is
  /// divided by it so outlines are equally thick on big and small things.
  static Paint stroke({
    double scale = 1,
    Color color = Palette.ink,
    double width = outline,
  }) => _stroke
    ..color = color
    ..strokeWidth = width / scale;

  /// Fills [path] with [color] and draws the standard outline around it.
  static void shape(
    Canvas canvas,
    Path path,
    Color color, {
    double scale = 1,
    bool soft = false,
  }) {
    canvas.drawPath(path, fill(color));
    canvas.drawPath(
      path,
      soft
          ? stroke(scale: scale, color: Palette.inkSoft, width: softOutline)
          : stroke(scale: scale),
    );
  }

  /// Same as [shape] for a rounded rectangle.
  static void roundRect(
    Canvas canvas,
    Rect rect,
    double radius,
    Color color, {
    double scale = 1,
  }) {
    shape(
      canvas,
      Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius))),
      color,
      scale: scale,
    );
  }

  /// Same as [shape] for a circle.
  static void circle(
    Canvas canvas,
    Offset center,
    double radius,
    Color color, {
    double scale = 1,
    bool soft = false,
  }) {
    shape(
      canvas,
      Path()..addOval(Rect.fromCircle(center: center, radius: radius)),
      color,
      scale: scale,
      soft: soft,
    );
  }

  /// A polygon with every corner rounded off by up to [radius].
  /// This is what turns spiky triangles into friendly, bouncy shapes.
  static Path roundedPolygon(List<Offset> points, double radius) {
    final path = Path();
    final n = points.length;
    for (var i = 0; i < n; i++) {
      final prev = points[(i - 1 + n) % n];
      final corner = points[i];
      final next = points[(i + 1) % n];

      final toPrev = prev - corner;
      final toNext = next - corner;
      // Don't round more than half of either neighbouring edge.
      final r = min(radius, min(toPrev.distance, toNext.distance) / 2);
      final a = corner + toPrev / toPrev.distance * r;
      final b = corner + toNext / toNext.distance * r;

      if (i == 0) {
        path.moveTo(a.dx, a.dy);
      } else {
        path.lineTo(a.dx, a.dy);
      }
      path.quadraticBezierTo(corner.dx, corner.dy, b.dx, b.dy);
    }
    return path..close();
  }
}
