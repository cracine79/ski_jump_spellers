import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../logic/app_settings.dart';

/// One frame of the skier art, as listed in skier_sheet.json.
///
/// Every frame belongs on a same-size "canvas" with its anchor point at
/// the same spot, so frames line up when they're swapped. To save space
/// the sheet only stores each frame's visible pixels ([source]), plus
/// where they go on that canvas ([offset]).
class SkierFrame {
  const SkierFrame({
    required this.name,
    required this.source,
    required this.offset,
    required this.anchor,
    required this.canvasSize,
    required this.kind,
    required this.sprite,
  });

  /// E.g. "spin360_3".
  final String name;

  /// Where the frame's pixels are on the sheet.
  final ui.Rect source;

  /// Where those pixels go on the frame's canvas.
  final ui.Offset offset;

  /// The point to position the frame by, on its canvas: the bottom of
  /// the skis (ground poses), the middle of the body (airborne poses) or
  /// the middle (portraits).
  final ui.Offset anchor;

  /// The size of the frame's canvas (the same for every body frame).
  final ui.Size canvasSize;

  /// "ground", "ground_low", "air" or "portrait".
  final String kind;

  /// A Flame sprite for the frame's pixels.
  final Sprite sprite;

  bool get isAirborne => kind == 'air';

  /// Draws the frame so its anchor lands on [at], [scale] times its size
  /// on the sheet.
  void render(
    ui.Canvas canvas, {
    required ui.Offset at,
    required double scale,
    ui.Paint? paint,
  }) {
    final topLeft = at + (offset - anchor) * scale;
    sprite.render(
      canvas,
      position: Vector2(topLeft.dx, topLeft.dy),
      size: Vector2(source.width, source.height) * scale,
      overridePaint: paint,
    );
  }
}

/// A skier's sprite sheet: the image plus every frame and animation
/// listed in the JSON made by tools/build_skier_sheet.py. Each character
/// with art has their own.
///
/// Load it with [load]. Each sheet is loaded only once and shared by the
/// game and the on-screen portraits.
class SkierSheet {
  SkierSheet._(this.image, this.frames, this.animations, this.helmetWidth);

  /// The chosen character's folder (see [AppSettings.character]).
  static String get folder => AppSettings.character.artFolder!;

  final ui.Image image;
  final Map<String, SkierFrame> frames;

  /// Animation name → its frame names in order, e.g. "landing" →
  /// [landing_1, landing_2, landing_3].
  final Map<String, List<String>> animations;

  /// How wide the skier's helmet is on the sheet, in pixels: the same in
  /// every body frame. The game sizes the skier by it.
  final double helmetWidth;

  static final Map<String, Future<SkierSheet>> _loading = {};
  static final Map<String, SkierSheet> _loaded = {};

  /// The chosen character's sheet (or the one in [folder]), if it has
  /// finished loading (otherwise null).
  static SkierSheet? loadedFor([String? folder]) =>
      _loaded[folder ?? SkierSheet.folder];

  /// The chosen character's sheet, if it has finished loading.
  static SkierSheet? get loaded => loadedFor();

  /// Loads the chosen character's sheet, or the one in [folder] (only the
  /// first call for each actually loads it).
  static Future<SkierSheet> load([String? folder]) {
    final f = folder ?? SkierSheet.folder;
    return _loading[f] ??= _load(f);
  }

  static Future<SkierSheet> _load(String folder) async {
    final text = await rootBundle.loadString('${folder}skier_sheet.json');
    final json = jsonDecode(text) as Map<String, dynamic>;
    final image = await Images(prefix: folder).load(json['image'] as String);

    final frames = <String, SkierFrame>{};
    (json['frames'] as Map<String, dynamic>).forEach((name, value) {
      final f = value as Map<String, dynamic>;
      double n(Map<String, dynamic> m, String key) =>
          (m[key] as num).toDouble();
      final source = ui.Rect.fromLTWH(
        n(f, 'x'),
        n(f, 'y'),
        n(f, 'w'),
        n(f, 'h'),
      );
      final offset = f['offset'] as Map<String, dynamic>;
      final anchor = f['anchor'] as Map<String, dynamic>;
      final canvas = f['canvas'] as Map<String, dynamic>;
      frames[name] = SkierFrame(
        name: name,
        source: source,
        offset: ui.Offset(n(offset, 'x'), n(offset, 'y')),
        anchor: ui.Offset(n(anchor, 'x'), n(anchor, 'y')),
        canvasSize: ui.Size(n(canvas, 'w'), n(canvas, 'h')),
        kind: f['kind'] as String,
        sprite: Sprite(
          image,
          srcPosition: Vector2(source.left, source.top),
          srcSize: Vector2(source.width, source.height),
        ),
      );
    });

    final animations = {
      for (final e in (json['animations'] as Map<String, dynamic>).entries)
        e.key: [for (final name in e.value as List<dynamic>) name as String],
    };
    final helmet = (json['helmetWidth'] as num?)?.toDouble();
    if (helmet == null) {
      throw StateError(
        'skier_sheet.json has no helmetWidth: rerun tools/build_skier_sheet.py',
      );
    }
    return _loaded[folder] = SkierSheet._(image, frames, animations, helmet);
  }

  /// The frame called [name]. Stops with a clear message if it's missing
  /// (for example after renaming an animation in the build script).
  SkierFrame frame(String name) {
    final f = frames[name];
    if (f == null) {
      throw StateError('No frame "$name" in skier_sheet.json');
    }
    return f;
  }

  /// Builds a Flame [SpriteAnimation] from [frameNames], showing each for
  /// the matching entry in [stepTimes] (seconds).
  SpriteAnimation animation(
    List<String> frameNames,
    List<double> stepTimes, {
    bool loop = false,
  }) {
    return SpriteAnimation.variableSpriteList(
      [for (final name in frameNames) frame(name).sprite],
      stepTimes: stepTimes,
      loop: loop,
    );
  }
}
