import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../ski_game.dart';
import '../theme.dart';
import '../../logic/themes.dart';

/// The snowy ridge (cornice) the jumps are built into. It spans the whole
/// width of the mountain, and past its crest there's only sky and mist,
/// so it looks like the slope drops away and nobody can see the landing.
///
/// [reveal] goes from 0 to 1 while the skier is in the air: the mist lifts
/// and the slope beyond comes into view.
///
/// It lives in the scenery layer with a priority based on its depth, so
/// anything beyond the crest is drawn *before* it (and gets covered), and
/// anything nearer is drawn after it.
class Ridge extends Component with HasGameReference<SkiGame> {
  Ridge({required this.baseZ, required this.crestZ, required this.height})
    : super(priority: -(crestZ * 10000).round());

  /// World z of the bottom of the ridge, and of its crest.
  final double baseZ, crestZ;

  /// How high the crest stands, in world pixels.
  final double height;

  /// 0 = everything beyond hidden, 1 = fully revealed.
  double reveal = 0;

  @override
  void update(double dt) {
    super.update(dt);
    // Remove once it has scrolled off the bottom and the mist is gone.
    if (reveal >= 1 &&
        game.yAtDepth(crestZ - game.traveled) > game.viewBottom + 60) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final dBase = baseZ - game.traveled, dCrest = crestZ - game.traveled;
    if (dCrest <= 0.12) return;
    final w = game.size.x;
    final top = game.viewTop;
    final crestY = game.yAtDepth(dCrest) - height / dCrest;
    final baseY = game.yAtDepth(max(dBase, 0.12));

    if (reveal < 1) _paintSkyBeyond(canvas, w, top, crestY);

    // The ridge face, shaded from blue at its foot to bright at the crest.
    final face = Rect.fromLTRB(0, crestY, w, baseY);
    canvas.drawRect(
      face,
      Paint()
        ..shader = Gradient.linear(Offset(0, baseY), Offset(0, crestY), [
          Scene.snowShade,
          Scene.snowHighlight,
        ]),
    );
    // Wind ripples across the face.
    for (final t in [0.35, 0.7]) {
      final y = baseY + (crestY - baseY) * t;
      canvas.drawLine(
        Offset(0, y),
        Offset(w, y),
        GameStyle.stroke(color: Scene.snowShadow, width: 2 / dCrest),
      );
    }

    // A fluffy, overhanging cornice along the crest (outlines first, then
    // fills, so the bumps merge into one soft shape).
    final r = 13 / dCrest;
    final centers = <Offset>[
      for (var x = -r; x < w + r; x += r * 1.3)
        Offset(x, crestY + sin(x / r * 1.7 + crestZ * 40) * r * 0.25),
    ];
    final outline = GameStyle.stroke(
      color: Palette.inkSoft,
      width: GameStyle.softOutline * 2,
    );
    for (final c in centers) {
      canvas.drawCircle(c, r, outline);
    }
    final shade = GameStyle.fill(Scene.snowShadow);
    for (final c in centers) {
      canvas.drawCircle(c + Offset(0, r * 0.35), r, shade);
    }
    final snow = GameStyle.fill(Scene.snowHighlight);
    for (final c in centers) {
      canvas.drawCircle(c, r, snow);
    }
  }

  /// Sky and drifting mist above the crest, hiding everything beyond.
  void _paintSkyBeyond(Canvas canvas, double w, double top, double crestY) {
    if (crestY <= top) return;
    final fade = 1 - reveal;
    // As the mist lifts, its lower edge rises away from the crest.
    final lift = (crestY - top) * _ease(reveal);
    final bottom = crestY - lift + 2;
    final area = Rect.fromLTRB(0, top, w, bottom);
    canvas.drawRect(
      area,
      Paint()
        ..shader = Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [
            Scene.sky.withValues(alpha: fade),
            Scene.skyLight.withValues(alpha: fade),
            Scene.horizon.withValues(alpha: fade),
            Scene.snowHighlight.withValues(alpha: fade),
          ],
          [0, 0.45, 0.8, 1],
        ),
    );

    // Soft mist puffs drifting along just above the crest.
    final mist = Paint()
      ..color = Scene.snowHighlight.withValues(alpha: 0.85 * fade)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    final t = game.time;
    final puff = max(28.0, (bottom - top) * 0.18);
    for (var i = 0; i < 7; i++) {
      final x =
          ((i / 6) * (w + puff * 2) + t * 12 * (i.isEven ? 1 : -1)) %
              (w + puff * 2) -
          puff;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, bottom - puff * 0.35),
          width: puff * 3.2,
          height: puff * 1.3,
        ),
        mist,
      );
    }
  }
}

/// Smooth easing from 0 to 1.
double _ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}
