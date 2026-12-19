import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flame/components.dart';

import '../landing_sheet.dart';
import '../ski_game.dart';
import '../theme.dart';
import '../../logic/themes.dart';

/// The landing after a jump, lying flat on the snow: a groomed run across
/// the whole slope after a right answer, or a wide hazard patch under the
/// skier's lane after a wrong one.
///
/// It's only made at takeoff (so nothing can be seen early), out of sight
/// behind the ridge and its mist until the reveal.
///
/// The art is drawn flat, straight from above, and laid onto the slope in
/// true perspective: cut into thin strips across the run, each placed at
/// its own depth, so it narrows and foreshortens like real ground.
class LandingPatch extends Component with HasGameReference<SkiGame> {
  LandingPatch({
    required this.kind,
    required this.centerX,
    required this.width,
    required this.startZ,
    required this.length,
  }) : super(priority: -(1 << 30)); // Flat on the snow: drawn first.

  final LandingKind kind;

  /// The middle of the patch across the slope, and its width (world
  /// pixels, as at the skier's depth).
  final double centerX, width;

  /// World z of the near (bottom) edge, and how long it is in depth units.
  final double startZ, length;

  /// How wide each kind of landing is, in lanes: the good runs fill the
  /// whole slope; hazards are a big patch under the skier's lane.
  static const double goodLanes = 3.0, hazardLanes = 2.6;

  /// How long the patch looks compared with the picture's own shape, seen
  /// just in front of the skier (1 = as drawn; less = a little squashed,
  /// like ground seen at an angle).
  static const double stretch = 0.75;

  /// Builds the landing for [kind] in [lane]: centred on the slope for a
  /// good run; for a hazard, centred on the lane but kept on the slope.
  /// Its near edge is a little before [landingZ], so the skier lands in it.
  static LandingPatch forLane(
    SkiGame game,
    LandingSheet sheet,
    LandingKind kind,
    int lane,
    double landingZ,
  ) {
    final lanes = kind.isGood ? goodLanes : hazardLanes;
    final width = game.laneWidth * lanes;
    final room = game.pisteHalfWidth - width / 2;
    final centerX = kind.isGood
        ? 0.0
        : game.laneWorldX(lane).clamp(-room, room).toDouble();
    final screenH = width * sheet.aspect(kind) * stretch;
    final p = min(0.6, game.pixelsToDepth(screenH));
    final length = 1 / (1 - p) - 1;
    return LandingPatch(
      kind: kind,
      centerX: centerX,
      width: width,
      startZ: landingZ - length * 0.25,
      length: length,
    );
  }

  /// Strips the picture is cut into, across the run.
  static const int strips = 24;

  static ImageShader? _shader;
  static Image? _shaderImage;
  final Paint _paint = Paint();

  @override
  void update(double dt) {
    super.update(dt);
    final d1 = startZ + length - game.traveled;
    if (d1 < 0.2 || game.yAtDepth(d1) > game.viewBottom + 20) {
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    final sheet = LandingSheet.loaded;
    if (sheet == null) return;
    final z0 = startZ, z1 = startZ + length;
    if (z1 - game.traveled <= 0.2) return;
    final hw = width / 2;
    final x = centerX;
    Offset at(double wx, double z) =>
        game.project(wx, max(z - game.traveled, 0.2)).toOffset();

    if (!identical(_shaderImage, sheet.image)) {
      _shaderImage = sheet.image;
      _shader = ImageShader(
        sheet.image,
        TileMode.clamp,
        TileMode.clamp,
        Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
        filterQuality: FilterQuality.medium,
      );
    }
    final src = sheet.frame(kind);
    final positions = <Offset>[];
    final uvs = <Offset>[];
    for (var i = 0; i < strips; i++) {
      final a = i / strips, b = (i + 1) / strips;
      final za = z0 + (z1 - z0) * a, zb = z0 + (z1 - z0) * b;
      if (zb - game.traveled <= 0.2) continue; // Gone past the camera.
      // Near edge of the patch = bottom of the picture.
      final va = src.bottom - src.height * a, vb = src.bottom - src.height * b;
      final la = at(x - hw, za), ra = at(x + hw, za);
      final lb = at(x - hw, zb), rb = at(x + hw, zb);
      positions.addAll([la, ra, lb, ra, rb, lb]);
      uvs.addAll([
        Offset(src.left, va),
        Offset(src.right, va),
        Offset(src.left, vb),
        Offset(src.right, va),
        Offset(src.right, vb),
        Offset(src.left, vb),
      ]);
    }
    if (positions.isEmpty) return;
    _paint.shader = _shader;
    canvas.drawVertices(
      Vertices(VertexMode.triangles, positions, textureCoordinates: uvs),
      BlendMode.modulate,
      _paint,
    );
  }
}

/// Leaves and snow flying out of the bushes (or straw from the hay) as
/// the skier tumbles through.
class LeafBurst extends Component with HasGameReference<SkiGame> {
  LeafBurst({
    required this.at,
    required this.size,
    this.colors = const [Palette.pine, Palette.pineLight, Palette.pineDark],
    this.count = 18,
    Random? random,
  }) : _random = random ?? Random(),
       super(priority: 12);

  /// Where they burst from (world coordinates), and how big a leaf is.
  final Offset at;
  final double size;
  final List<Color> colors;
  final int count;
  final Random _random;

  static const double life = 1.2;
  double _t = 0;
  late final List<_Bit> _bits = [
    for (var i = 0; i < count; i++)
      _Bit(
        velocity: Offset(
          (_random.nextDouble() * 2 - 1) * 220,
          -120 - _random.nextDouble() * 260,
        ),
        spin: (_random.nextDouble() * 2 - 1) * 10,
        leaf: i % 3 != 0, // Every third bit is a puff of snow.
        color: colors[i % colors.length],
      ),
  ];

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;
    if (_t >= life) removeFromParent();
  }

  @override
  void render(Canvas canvas) {
    final fade = 1 - _t / life;
    for (final b in _bits) {
      final p = at + b.velocity * _t + Offset(0, 420 * _t * _t);
      if (b.leaf) {
        canvas.save();
        canvas.translate(p.dx, p.dy);
        canvas.rotate(b.spin * _t);
        final leaf = Rect.fromCenter(
          center: Offset.zero,
          width: size,
          height: size * 0.55,
        );
        canvas.drawOval(leaf, GameStyle.fill(b.color.withValues(alpha: fade)));
        canvas.drawOval(
          leaf,
          GameStyle.stroke(
            color: Palette.ink.withValues(alpha: fade),
            width: 1.5,
          ),
        );
        canvas.restore();
      } else {
        canvas.drawCircle(
          p,
          size * 0.45 * (1 + _t),
          GameStyle.fill(Scene.snowHighlight.withValues(alpha: fade * 0.9)),
        );
      }
    }
  }
}

class _Bit {
  _Bit({
    required this.velocity,
    required this.spin,
    required this.leaf,
    required this.color,
  });
  final Offset velocity;
  final double spin;
  final bool leaf;
  final Color color;
}
