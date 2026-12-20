import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../obstacle_sheet.dart';
import '../ski_game.dart';
import '../theme.dart';
import '../../logic/themes.dart';

/// Spawns and holds all the decorations beside the run.
///
/// Each side of the run has a "next spawn" position up ahead. Whenever the
/// slope we can see reaches it, we place a group (a cluster of trees, some
/// rocks, a cabin...) and move the marker a random distance further on.
/// Nothing is ever placed on the run itself, so the lanes stay clear.
class SceneryLayer extends Component with HasGameReference<SkiGame> {
  SceneryLayer() : super(priority: 0);

  /// The theme's own pictures for the decorations, or null to draw them
  /// in code (the classic theme, or while they load).
  ObstacleSheet? art;

  @override
  void onLoad() {
    // Loads in the background (usually already loaded from an earlier
    // run): the game starts straight away, drawing in code until then.
    final theme = ActiveTheme.current.value;
    if (!theme.ownScenery) return;
    art = SceneryArt.loadedTheme(theme.id);
    if (art == null) {
      SceneryArt.forTheme(theme.id).then((sheet) => art = sheet);
    }
  }

  final Random _random = Random();
  final Map<int, double> _nextZ = {};
  double _noCabinUntilZ = 0;

  @override
  void update(double dt) {
    super.update(dt);
    if (game.size.x == 0) return;

    // First frame: start at the bottom of the screen so the whole slope
    // gets filled straight away.
    if (_nextZ.isEmpty) {
      _nextZ[-1] = _nextZ[1] = game.traveled + game.nearDepth * 0.85;
    }

    // Spawn just beyond the top of the screen, but never past the ridge
    // while a jump's landing is still a secret.
    var spawnUntil = game.traveled + game.farDepth + 0.12;
    final limit = game.jumps.sceneryLimitZ;
    // A group can spread up to 70 px deeper than where it starts, so stop
    // starting groups a little before the ridge.
    if (limit != null) {
      spawnUntil = min(spawnUntil, limit - game.pixelsToDepth(75));
    }
    for (final side in [-1, 1]) {
      while (_nextZ[side]! < spawnUntil) {
        // Leave room around the finish arch for the crowd.
        if (!game.finish.blocksScenery(_nextZ[side]!)) {
          _spawnGroup(side, _nextZ[side]!);
        }
        _nextZ[side] =
            _nextZ[side]! + game.pixelsToDepth(55 + _random.nextDouble() * 95);
      }
    }
  }

  double _rand(double min, double max) =>
      min + _random.nextDouble() * (max - min);

  /// A world x on [side] for something [halfWidth] wide, never on the run.
  double _placeX(int side, double halfWidth, {double extra = 0}) {
    final inner = game.pisteHalfWidth + 20; // Clear of the snowbank.
    final spread = max(40.0, game.size.x * 0.6 - game.pisteHalfWidth);
    return side * (inner + halfWidth + extra + _random.nextDouble() * spread);
  }

  /// Pushes [x] outward if it would poke onto the run.
  double _keepOffRun(int side, double x, double halfWidth) {
    final inner = game.pisteHalfWidth + 20;
    return side * max(side * x, inner + halfWidth);
  }

  /// Half the width of [frame] at [factor]: the picture's width when this
  /// world has one (some are bigger than the code-drawn version), else
  /// [codeWidth].
  double _halfWidth(String frame, double codeWidth, double factor) {
    final sheet = art;
    final f = sheet?.frames[frame];
    final width = f == null ? codeWidth : f.source.width / sheet!.pixelsPerLane;
    return width * factor / 2;
  }

  void _spawnGroup(int side, double z) {
    final roll = _random.nextDouble();

    if (roll < 0.40) {
      // A cluster of 2–4 trees of mixed sizes.
      final count = 3 + _random.nextInt(3);
      final centerX = _placeX(side, Tree.gridWidth);
      for (var i = 0; i < count; i++) {
        final factor = _rand(1.2, 2.2);
        final half = Tree.gridWidth * factor / 2;
        final x = _keepOffRun(side, centerX + _rand(-45, 45), half);
        add(_randomTree(x, z + game.pixelsToDepth(_rand(0, 70)), factor));
      }
    } else if (roll < 0.52) {
      // One big tree.
      final factor = _rand(2.0, 2.6);
      add(_randomTree(_placeX(side, Tree.gridWidth * factor / 2), z, factor));
    } else if (roll < 0.64) {
      // Rocks, sometimes with a bush.
      final factor = _rand(0.8, 1.3);
      final x = _placeX(side, _halfWidth('rock', Rock.gridWidth, factor));
      add(Rock(worldX: x, worldZ: z, factor: factor));
      // A picture rock gets no little copy beside it: too small to read.
      if (art?.frames['rock'] == null && _random.nextBool()) {
        add(
          Rock(
            worldX: _keepOffRun(side, x + _rand(-30, 30), Rock.gridWidth * 0.4),
            worldZ: z + game.pixelsToDepth(_rand(15, 40)),
            factor: 0.7,
          ),
        );
      } else {
        add(
          Bush(
            worldX: _keepOffRun(
              side,
              x + side * (_halfWidth('rock', Rock.gridWidth, factor) + 10),
              Bush.gridWidth * 0.5,
            ),
            worldZ: z + game.pixelsToDepth(10),
            factor: 1,
          ),
        );
      }
    } else if (roll < 0.76) {
      // A little row of snowy bushes.
      final x = _placeX(side, Bush.gridWidth);
      for (var i = 0; i < 2 + _random.nextInt(2); i++) {
        final factor = _rand(0.9, 1.3);
        add(
          Bush(
            worldX: _keepOffRun(
              side,
              x + _rand(-35, 35),
              Bush.gridWidth * factor / 2,
            ),
            worldZ: z + game.pixelsToDepth(i * 22.0),
            factor: factor,
          ),
        );
      }
    } else if (roll < 0.82) {
      final snowmanFactor = _rand(1.1, 1.3);
      add(
        Snowman(
          worldX: _placeX(
            side,
            _halfWidth('snowman', Snowman.gridWidth * 1.2, snowmanFactor),
          ),
          worldZ: z,
          factor: snowmanFactor,
        ),
      );
    } else if (roll < 0.88 && z > _noCabinUntilZ) {
      // A cabin now and then, set back from the run with a tree beside it.
      const factor = 1.3;
      final x = _placeX(side, Cabin.gridWidth * factor / 2, extra: 10);
      add(Cabin(worldX: x, worldZ: z, factor: factor));
      add(_randomTree(x + side * 70, z + game.pixelsToDepth(20), 1.8));
      _noCabinUntilZ = z + game.pixelsToDepth(1600);
    } else {
      // A few moguls.
      final x = _placeX(side, Mogul.gridWidth);
      for (var i = 0; i < 1 + _random.nextInt(3); i++) {
        final factor = _rand(1.0, 1.5);
        add(
          Mogul(
            worldX: _keepOffRun(
              side,
              x + _rand(-30, 30),
              Mogul.gridWidth * factor / 2,
            ),
            worldZ: z + game.pixelsToDepth(i * 25.0),
            factor: factor,
          ),
        );
      }
    }
  }

  Tree _randomTree(double x, double z, double factor) {
    return Tree(
      worldX: x,
      worldZ: z,
      factor: factor,
      shape: _random.nextDouble() < 0.6 ? TreeShape.pine : TreeShape.fir,
      snowy: _random.nextDouble() < 0.35,
    );
  }
}

/// Base class for one decoration standing on the slope.
///
/// It has a fixed spot in the world ([worldX], [worldZ]). Every frame we
/// work out its depth, then place and scale it with the game's perspective.
/// Its art is drawn on a small grid (e.g. 40 × 56 for a tree) and scaled.
abstract class Scenery extends PositionComponent
    with HasGameReference<SkiGame> {
  Scenery({
    required this.worldX,
    required this.worldZ,
    required this.gridW,
    required double gridH,
    required double factor,
  }) : super(
         size: Vector2(gridW, gridH) * factor,
         anchor: Anchor.bottomCenter,
         // Farther things get a lower priority, so they're drawn first
         // and nearer things overlap them.
         priority: -(worldZ * 10000).round(),
       );

  final double worldX;
  final double worldZ;
  final double gridW;

  @override
  void update(double dt) {
    super.update(dt);
    final d = worldZ - game.traveled;
    if (d < 0.1) {
      removeFromParent();
      return;
    }
    position.setFrom(game.project(worldX, d));
    scale.setAll(1 / d);
    // Gone below the bottom of the screen?
    if (position.y - size.y * scale.y > game.viewBottom) {
      removeFromParent();
    }
  }

  /// Its name on a theme's scenery sheet ("pine", "cabin"...), or null
  /// if it's always drawn in code.
  String? get artName => null;

  @override
  void render(Canvas canvas) {
    final s = size.x / gridW;
    canvas.save();
    canvas.scale(s);
    final name = artName;
    final layer = parent;
    final art = name == null
        ? null
        : (layer is SceneryLayer ? layer.art : null) ??
              SceneryArt.loadedTheme(ActiveTheme.current.value.id);
    if (art != null && art.frames.containsKey(name)) {
      // The theme's picture, standing where the code-drawn one would,
      // one sheet "lane" per grid unit.
      art.render(
        canvas,
        name!,
        at: Offset(gridW / 2, size.y / s),
        lanePixels: 1,
      );
    } else {
      paintArt(canvas, s * scale.x);
    }
    canvas.restore();
  }

  /// Draw the decoration on its grid. [scale] is the total scale, used to
  /// keep outlines the same thickness on screen.
  void paintArt(Canvas canvas, double scale);
}

// ── Trees ─────────────────────────────────────────────────────────

enum TreeShape {
  /// Tall, with three pointed tiers.
  pine,

  /// Short and chubby, with two wide tiers.
  fir,
}

class Tree extends Scenery {
  Tree({
    required super.worldX,
    required super.worldZ,
    required super.factor,
    this.shape = TreeShape.pine,
    this.snowy = false,
  }) : super(gridW: gridWidth, gridH: gridHeight);

  static const double gridWidth = 40, gridHeight = 56;

  final TreeShape shape;

  @override
  String? get artName => shape == TreeShape.pine ? 'pine' : 'fir';

  /// Extra snow piled on each tier.
  final bool snowy;

  @override
  void paintArt(Canvas canvas, double scale) =>
      paintTree(canvas, scale, shape: shape, snowy: snowy);

  /// Draws a tree on a 40 × 56 grid. Static so menus can reuse it.
  static void paintTree(
    Canvas canvas,
    double scale, {
    TreeShape shape = TreeShape.pine,
    bool snowy = false,
  }) {
    canvas.drawOval(
      const Rect.fromLTWH(3, 49, 38, 8),
      GameStyle.fill(Scene.snowShadow),
    );
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(16, 43, 8, 10),
      3,
      Scene.trunk,
      scale: scale,
    );

    final snow = snowy ? 0.62 : 0.4;
    switch (shape) {
      case TreeShape.pine:
        _tier(canvas, scale, 20, 48, 19, snow, 5);
        _tier(canvas, scale, 9, 34, 15, snow, 5);
        _tier(canvas, scale, 0, 21, 10.5, snow, 4);
      case TreeShape.fir:
        _tier(canvas, scale, 14, 48, 20, snow, 9);
        _tier(canvas, scale, 1, 32, 15.5, snow, 8);
    }
  }

  static void _tier(
    Canvas canvas,
    double scale,
    double top,
    double bottom,
    double halfWidth,
    double snow,
    double round,
  ) {
    final tier = GameStyle.roundedPolygon([
      Offset(20, top),
      Offset(20 + halfWidth, bottom),
      Offset(20 - halfWidth, bottom),
    ], round);

    canvas.drawPath(tier, GameStyle.fill(Scene.pine));
    canvas.save();
    canvas.clipPath(tier);
    // Light from the left: a bright left edge and a shaded right side.
    canvas.drawRect(
      Rect.fromLTRB(0, top, 20 - halfWidth * 0.55, bottom),
      GameStyle.fill(Scene.pineLight),
    );
    canvas.drawRect(
      Rect.fromLTRB(22, top, 40, bottom),
      GameStyle.fill(Scene.pineDark),
    );
    // Snow on top, with lavender shading underneath.
    final capBottom = top + (bottom - top) * snow;
    canvas.drawOval(
      Rect.fromLTRB(
        20 - halfWidth - 2,
        top - 10,
        20 + halfWidth + 2,
        capBottom + 2,
      ),
      GameStyle.fill(Scene.snowShadow),
    );
    canvas.drawOval(
      Rect.fromLTRB(
        20 - halfWidth - 2,
        top - 10,
        20 + halfWidth + 2,
        capBottom,
      ),
      GameStyle.fill(Scene.snowHighlight),
    );
    canvas.restore();
    canvas.drawPath(tier, GameStyle.stroke(scale: scale));
  }
}

// ── Rocks and bushes ──────────────────────────────────────────────

/// A chunky boulder with snow on top.
class Rock extends Scenery {
  Rock({required super.worldX, required super.worldZ, required super.factor})
    : super(gridW: gridWidth, gridH: 28);

  @override
  String? get artName => 'rock';

  static const double gridWidth = 40;

  @override
  void paintArt(Canvas canvas, double scale) {
    canvas.drawOval(
      const Rect.fromLTWH(2, 22, 40, 7),
      GameStyle.fill(Scene.snowShadow),
    );
    final body = GameStyle.roundedPolygon(const [
      Offset(3, 26),
      Offset(5, 13),
      Offset(14, 4),
      Offset(27, 3),
      Offset(36, 12),
      Offset(38, 26),
    ], 6);
    canvas.drawPath(body, GameStyle.fill(Scene.rock));
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(
      const Rect.fromLTRB(25, 0, 40, 28),
      GameStyle.fill(Scene.rockDark),
    );
    canvas.drawOval(
      const Rect.fromLTRB(4, -4, 37, 12),
      GameStyle.fill(Scene.snowShadow),
    );
    canvas.drawOval(
      const Rect.fromLTRB(4, -4, 37, 10),
      GameStyle.fill(Scene.snowHighlight),
    );
    canvas.restore();
    canvas.drawPath(body, GameStyle.stroke(scale: scale));
  }
}

/// A round, snow-dusted bush.
class Bush extends Scenery {
  Bush({required super.worldX, required super.worldZ, required super.factor})
    : super(gridW: gridWidth, gridH: 26);

  @override
  String? get artName => 'bush';

  static const double gridWidth = 40;

  static final Path _shape = Path.combine(
    PathOperation.union,
    Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: const Offset(12, 16), radius: 9)),
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(22, 13), radius: 11)),
    ),
    Path()..addOval(Rect.fromCircle(center: const Offset(31, 17), radius: 8)),
  );

  @override
  void paintArt(Canvas canvas, double scale) {
    canvas.drawOval(
      const Rect.fromLTWH(3, 20, 36, 6),
      GameStyle.fill(Scene.snowShadow),
    );
    canvas.drawPath(_shape, GameStyle.fill(Scene.pine));
    canvas.save();
    canvas.clipPath(_shape);
    canvas.drawRect(
      const Rect.fromLTRB(0, 19, 40, 26),
      GameStyle.fill(Scene.pineDark),
    );
    final snow = GameStyle.fill(Scene.snowHighlight);
    canvas.drawOval(const Rect.fromLTRB(4, 3, 19, 12), snow);
    canvas.drawOval(const Rect.fromLTRB(13, -1, 31, 9), snow);
    canvas.drawOval(const Rect.fromLTRB(24, 6, 38, 13), snow);
    canvas.restore();
    canvas.drawPath(_shape, GameStyle.stroke(scale: scale));
  }
}

// ── Mogul, snowman, cabin ─────────────────────────────────────────

/// A mogul: a little bump of packed snow.
class Mogul extends Scenery {
  Mogul({required super.worldX, required super.worldZ, required super.factor})
    : super(gridW: gridWidth, gridH: 20);

  static const double gridWidth = 36;

  @override
  void paintArt(Canvas canvas, double scale) {
    canvas.drawOval(
      const Rect.fromLTWH(3, 7, 33, 13),
      GameStyle.fill(Scene.snowShadow),
    );
    final bump = Path()..addOval(const Rect.fromLTWH(1, 2, 31, 14));
    GameStyle.shape(canvas, bump, Scene.snow, scale: scale, soft: true);
    canvas.drawOval(
      const Rect.fromLTWH(7, 4.5, 12, 4.5),
      GameStyle.fill(Scene.snowHighlight),
    );
  }
}

/// A friendly snowman with a red scarf and a carrot nose.
class Snowman extends Scenery {
  Snowman({required super.worldX, required super.worldZ, required super.factor})
    : super(gridW: gridWidth, gridH: 50);

  @override
  String? get artName => 'snowman';

  static const double gridWidth = 32;

  @override
  void paintArt(Canvas canvas, double scale) {
    canvas.drawOval(
      const Rect.fromLTWH(4, 43, 28, 7),
      GameStyle.fill(Scene.snowShadow),
    );

    // Stick arms.
    final arm = GameStyle.stroke(scale: scale, color: Scene.trunk);
    canvas.drawLine(const Offset(9, 28), const Offset(1, 21), arm);
    canvas.drawLine(const Offset(23, 28), const Offset(31, 21), arm);

    // Body and head.
    GameStyle.circle(
      canvas,
      const Offset(16, 36),
      11,
      Scene.snow,
      scale: scale,
    );
    GameStyle.circle(
      canvas,
      const Offset(16, 15),
      8.5,
      Scene.snow,
      scale: scale,
    );

    // Scarf.
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(8, 22, 16, 4.5),
      2.2,
      Palette.red,
      scale: scale,
    );
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(18, 23, 4.5, 9),
      2.2,
      Palette.red,
      scale: scale,
    );

    // Face: eyes, rosy cheeks, carrot nose.
    final eye = Paint()..color = Palette.ink;
    canvas.drawCircle(const Offset(13, 13), 1.3, eye);
    canvas.drawCircle(const Offset(19, 13), 1.3, eye);
    final cheek = GameStyle.fill(Palette.sunsetPink);
    canvas.drawCircle(const Offset(11, 17), 1.6, cheek);
    canvas.drawCircle(const Offset(21, 17), 1.6, cheek);
    final nose = GameStyle.roundedPolygon(const [
      Offset(15, 15),
      Offset(24, 17),
      Offset(15, 18.5),
    ], 1);
    GameStyle.shape(canvas, nose, Palette.orange, scale: scale);

    // Buttons.
    for (final y in [32.0, 38.0]) {
      canvas.drawCircle(Offset(16, y), 1.4, eye);
    }
  }
}

/// A cosy log cabin with a snowy roof, a glowing window and chimney smoke.
class Cabin extends Scenery {
  Cabin({required super.worldX, required super.worldZ, required super.factor})
    : super(gridW: gridWidth, gridH: 76);

  @override
  String? get artName => 'cabin';

  static const double gridWidth = 80;

  @override
  void paintArt(Canvas canvas, double scale) {
    canvas.drawOval(
      const Rect.fromLTWH(4, 66, 78, 10),
      GameStyle.fill(Scene.snowShadow),
    );

    // Chimney (the roof will cover its bottom).
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(52, 12, 10, 20),
      2,
      Scene.rockDark,
      scale: scale,
    );
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(50, 9, 14, 6),
      3,
      Scene.snowHighlight,
      scale: scale,
    );

    // Log walls.
    const walls = Rect.fromLTWH(12, 34, 56, 36);
    canvas.drawRect(walls, GameStyle.fill(Scene.wood));
    final log = GameStyle.stroke(
      scale: scale,
      color: Scene.woodDark,
      width: GameStyle.outline * 0.6,
    );
    for (var y = walls.top + 7; y < walls.bottom; y += 7) {
      canvas.drawLine(Offset(walls.left, y), Offset(walls.right, y), log);
    }
    canvas.drawRect(walls, GameStyle.stroke(scale: scale));

    // Glowing windows and a red door.
    for (final x in [17.0, 52.0]) {
      final window = Rect.fromLTWH(x, 42, 11, 11);
      GameStyle.roundRect(canvas, window, 2, Palette.yellow, scale: scale);
      final bar = GameStyle.stroke(
        scale: scale,
        width: GameStyle.outline * 0.5,
      );
      canvas.drawLine(
        Offset(window.center.dx, window.top),
        Offset(window.center.dx, window.bottom),
        bar,
      );
      canvas.drawLine(
        Offset(window.left, window.center.dy),
        Offset(window.right, window.center.dy),
        bar,
      );
    }
    GameStyle.roundRect(
      canvas,
      const Rect.fromLTWH(34, 48, 12, 22),
      3,
      Palette.red,
      scale: scale,
    );
    canvas.drawCircle(
      const Offset(43, 60),
      1.3,
      GameStyle.fill(Palette.yellow),
    );

    // Roof covered in snow, with a lavender shadow underneath.
    final roof = GameStyle.roundedPolygon(const [
      Offset(40, 6),
      Offset(77, 38),
      Offset(3, 38),
    ], 6);
    canvas.drawPath(
      roof.shift(const Offset(0, 3)),
      GameStyle.fill(Scene.snowShadow),
    );
    GameStyle.shape(canvas, roof, Scene.snowHighlight, scale: scale);

    // Smoke puffs drifting up from the chimney.
    for (var i = 0; i < 3; i++) {
      final p = (game.time * 0.5 + i / 3) % 1;
      final c = Offset(57 + sin(p * 6) * 3 + p * 6, 6 - p * 26);
      final r = 2.5 + p * 4;
      canvas.drawCircle(
        c,
        r,
        Paint()..color = Scene.snowHighlight.withValues(alpha: 1 - p),
      );
      canvas.drawCircle(
        c,
        r,
        GameStyle.stroke(
          scale: scale,
          color: Palette.inkSoft.withValues(alpha: 0.5 * (1 - p)),
          width: GameStyle.softOutline,
        ),
      );
    }
  }
}

/// Each Shop theme's own pictures for the decorations beside the run:
/// assets/scenery/`<id>_sheet.png`, made by tools/build_theme_scenery.py.
/// Read like an obstacle sheet, with one sheet "lane" per grid unit.
abstract final class SceneryArt {
  static const String folder = 'assets/scenery/';

  static final Map<String, Future<ObstacleSheet?>> _loading = {};
  static final Map<String, ObstacleSheet> _loaded = {};

  /// A theme's pictures, if they have finished loading.
  static ObstacleSheet? loadedTheme(String themeId) => _loaded[themeId];

  /// Loads a theme's pictures (once), or null if it has none.
  static Future<ObstacleSheet?> forTheme(String themeId) =>
      _loading[themeId] ??= () async {
        try {
          return _loaded[themeId] = await ObstacleSheet.read(
            folder,
            '${themeId}_sheet',
          );
        } catch (_) {
          return null;
        }
      }();
}
