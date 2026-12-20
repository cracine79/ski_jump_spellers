import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flutter/services.dart' show rootBundle;

/// One obstacle picture on the sheet.
class ObstacleFrame {
  const ObstacleFrame({required this.source, required this.anchor});

  /// Where it is on the sheet, in pixels.
  final ui.Rect source;

  /// The point that sits on the snow (the middle, for the rolling snowman
  /// head and the ice), measured from the frame's top-left corner.
  final ui.Offset anchor;
}

/// The obstacle pictures: assets/characters/Obstacles/obstacle_sheet.png
/// and its JSON map, made by tools/build_obstacle_sheet.py.
///
/// The pictures are already sized against each other and the skier:
/// [pixelsPerLane] sheet pixels make one lane width.
class ObstacleSheet {
  ObstacleSheet._(this.image, this.frames, this.pixelsPerLane);

  static const String folder = 'assets/characters/Obstacles/';

  final ui.Image image;
  final Map<String, ObstacleFrame> frames;
  final double pixelsPerLane;

  ObstacleFrame frame(String name) =>
      frames[name] ?? (throw ArgumentError('No obstacle frame "$name"'));

  /// Draws [name] with its anchor at [at], [lanePixels] screen pixels per
  /// lane width (smaller when far away).
  void render(
    ui.Canvas canvas,
    String name, {
    required ui.Offset at,
    required double lanePixels,
    double angle = 0,
    ui.Paint? paint,
  }) {
    final f = frame(name);
    final scale = lanePixels / pixelsPerLane;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (angle != 0) canvas.rotate(angle);
    canvas.scale(scale);
    canvas.drawImageRect(
      image,
      f.source,
      ui.Rect.fromLTWH(
        -f.anchor.dx,
        -f.anchor.dy,
        f.source.width,
        f.source.height,
      ),
      paint ?? (ui.Paint()..filterQuality = ui.FilterQuality.medium),
    );
    canvas.restore();
  }

  /// Width of [name] in lanes.
  double widthInLanes(String name) => frame(name).source.width / pixelsPerLane;

  static Future<ObstacleSheet>? _loading;
  static ObstacleSheet? _loaded;

  /// The sheet, if it has finished loading.
  static ObstacleSheet? get loaded => _loaded;

  /// Loads the sheet (only once; later calls get the same one).
  static Future<ObstacleSheet> load() => _loading ??= _load();

  static final Map<String, Future<ObstacleSheet?>> _themes = {};
  static final Map<String, ObstacleSheet> _loadedThemes = {};

  /// A theme's obstacles, if they have finished loading.
  static ObstacleSheet? loadedTheme(String themeId) => _loadedThemes[themeId];

  /// A Shop theme's own obstacles (assets/characters/Obstacles/themes/,
  /// made by tools/build_theme_obstacles.py), or null if it has none (the
  /// classic theme). Each picture is named after the classic obstacle it
  /// replaces ("snowman"), its bumped version with "_hit" on the end.
  static Future<ObstacleSheet?> forTheme(String themeId) =>
      _themes[themeId] ??= () async {
        try {
          return _loadedThemes[themeId] = await read(
            '${folder}themes/',
            '${themeId}_sheet',
          );
        } catch (_) {
          return null;
        }
      }();

  static Future<ObstacleSheet> _load() async =>
      _loaded = await read(folder, 'obstacle_sheet');

  /// Reads `<dir><name>.png` and its JSON map. Any sheet made the same
  /// way can be read with it (the themed scenery uses it too).
  static Future<ObstacleSheet> read(String dir, String name) async {
    final text = await rootBundle.loadString('$dir$name.json');
    final json = jsonDecode(text) as Map<String, dynamic>;
    final image = await Images(prefix: dir).load('$name.png');
    double n(Object? v) => (v as num).toDouble();
    final frames = {
      for (final e in (json['frames'] as Map<String, dynamic>).entries)
        e.key: () {
          final f = e.value as Map<String, dynamic>;
          final anchor = f['anchor'] as List<dynamic>;
          return ObstacleFrame(
            source: ui.Rect.fromLTWH(
              n(f['x']),
              n(f['y']),
              n(f['w']),
              n(f['h']),
            ),
            anchor: ui.Offset(n(anchor[0]), n(anchor[1])),
          );
        }(),
    };
    return ObstacleSheet._(image, frames, n(json['pixelsPerLane']));
  }
}
