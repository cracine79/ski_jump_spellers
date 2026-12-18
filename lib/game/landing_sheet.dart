import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flame/cache.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../services/sound_effects.dart';

/// The kinds of landing behind a jump: two good runs for the right jump,
/// and six hazards for the wrong ones.
enum LandingKind {
  /// A groomed run with blue chevrons.
  chevrons('good_chevrons', isGood: true),

  /// A groomed run lined with flags.
  flags('good_flags', isGood: true),

  /// Big bumps: bounce over them, then wipe out.
  moguls('moguls', sound: HazardSound.bounce),

  /// Deep powder: faceplant, buried to the waist, then pop out.
  powder('powder', sound: HazardSound.poof),

  /// Hay bales: boing off them.
  hay('hay', sound: HazardSound.boing),

  /// An orange safety fence: get tangled, wiggle free.
  fence('fence', sound: HazardSound.rustle),

  /// A frozen pond: a long spin-out across the ice.
  pond('pond', sound: HazardSound.swish),

  /// Snowy bushes: tumble through with leaves and snow flying.
  bushes('bushes', sound: HazardSound.rustle);

  const LandingKind(this.frame, {this.isGood = false, this.sound});

  /// The picture's name on the landing sheet.
  final String frame;

  /// True for the right jump's landings.
  final bool isGood;

  /// The sound for landing in it (hazards only).
  final HazardSound? sound;

  static List<LandingKind> get good => values.where((k) => k.isGood).toList();
  static List<LandingKind> get hazards =>
      values.where((k) => !k.isGood).toList();

  /// A random landing: a good run if [good], otherwise a hazard. Never
  /// the same one as [last], so hazards don't repeat back to back.
  ///
  /// The flags run has its flags down both sides of the slope, so it's
  /// only used for the middle lane ([lane] 1): from a side lane the skier
  /// would land right on the flags.
  static LandingKind next({
    required bool good,
    LandingKind? last,
    required Random random,
    int lane = 1,
  }) {
    if (good && lane != 1) return LandingKind.chevrons;
    final choices = (good ? LandingKind.good : LandingKind.hazards)
      ..remove(last);
    return choices[random.nextInt(choices.length)];
  }
}

/// The landing pictures: assets/landings/landing_sheet.png and its JSON
/// map, made by tools/build_landing_sheet.py. Every picture is drawn flat,
/// straight from above, [pixelsPerLane] pixels wide.
class LandingSheet {
  LandingSheet._(this.image, this.frames, this.pixelsPerLane);

  static const String folder = 'assets/landings/';

  final ui.Image image;
  final Map<String, ui.Rect> frames;
  final double pixelsPerLane;

  ui.Rect frame(LandingKind kind) =>
      frames[kind.frame] ??
      (throw ArgumentError('No landing frame "${kind.frame}"'));

  /// How tall [kind] is compared with its width.
  double aspect(LandingKind kind) {
    final f = frame(kind);
    return f.height / f.width;
  }

  static Future<LandingSheet>? _loading;
  static LandingSheet? _loaded;

  /// The sheet, if it has finished loading.
  static LandingSheet? get loaded => _loaded;

  /// Loads the sheet (only once; later calls get the same one).
  static Future<LandingSheet> load() => _loading ??= _load();

  static Future<LandingSheet> _load() async {
    final text = await rootBundle.loadString('${folder}landing_sheet.json');
    final json = jsonDecode(text) as Map<String, dynamic>;
    final image = await Images(prefix: folder).load('landing_sheet.png');
    double n(Object? v) => (v as num).toDouble();
    final frames = {
      for (final e in (json['frames'] as Map<String, dynamic>).entries)
        e.key: () {
          final f = e.value as Map<String, dynamic>;
          return ui.Rect.fromLTWH(n(f['x']), n(f['y']), n(f['w']), n(f['h']));
        }(),
    };
    return _loaded = LandingSheet._(image, frames, n(json['pixelsPerLane']));
  }
}
