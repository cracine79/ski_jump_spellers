import 'package:flutter_tts/flutter_tts.dart';

import '../logic/app_settings.dart';

/// One of the device's built-in English reading voices.
class VoiceOption {
  const VoiceOption({
    required this.id,
    required this.name,
    required this.locale,
    this.quality = 'default',
  });

  /// The device's id for the voice (on Android, its name).
  final String id;
  final String name;

  /// Like "en-US" or "en-GB".
  final String locale;

  /// "premium", "enhanced" or "default". Premium and Enhanced voices sound
  /// much more natural; they're downloaded in the phone's settings.
  final String quality;

  /// Higher is nicer-sounding.
  int get rank => switch (quality) {
    'premium' => 2,
    'enhanced' => 1,
    _ => 0,
  };

  /// "Premium", "Enhanced", or null for a plain voice.
  String? get qualityLabel => switch (quality) {
    'premium' => 'Premium',
    'enhanced' => 'Enhanced',
    _ => null,
  };

  /// Where the accent is from, like "American" or "British".
  String get accent {
    final region = locale.replaceAll('_', '-').split('-').skip(1).firstOrNull;
    return switch (region?.toUpperCase()) {
      'US' => 'American',
      'GB' => 'British',
      'AU' => 'Australian',
      'IE' => 'Irish',
      'ZA' => 'South African',
      'IN' => 'Indian',
      'NZ' => 'New Zealand',
      'CA' => 'Canadian',
      'SC' => 'Scottish',
      _ => locale,
    };
  }

  /// What flutter_tts needs to switch to this voice.
  Map<String, String> toMap() => {
    'name': name,
    'locale': locale,
    'identifier': id,
  };
}

/// The English voices on the device, and which one the game uses: the one
/// picked in Settings ([AppSettings.voiceId]), or else the nicest one.
abstract final class Voices {
  /// Lists the device's voices. Tests swap in a fixed list.
  static Future<List<VoiceOption>> Function() loader = _fromDevice;

  static List<VoiceOption>? _cache;

  /// Silly voices (bells, robots, whispers) and the old, very robotic
  /// ones: not offered.
  static const Set<String> _novelty = {
    'Albert',
    'Bad News',
    'Bahh',
    'Bells',
    'Boing',
    'Bubbles',
    'Cellos',
    'Good News',
    'Jester',
    'Organ',
    'Superstar',
    'Trinoids',
    'Whisper',
    'Wobble',
    'Zarvox',
    'Fred',
    'Junior',
    'Kathy',
    'Ralph',
    'Eddy',
    'Flo',
    'Grandma',
    'Grandpa',
    'Reed',
    'Rocko',
    'Sandy',
    'Shelley',
  };

  /// English voices, nicest first (Premium, then Enhanced; American
  /// first within each). Empty if the device can't list them.
  static Future<List<VoiceOption>> english() async {
    if (_cache != null) return _cache!;
    List<VoiceOption> all;
    try {
      all = await loader();
    } catch (_) {
      all = const [];
    }
    final list = [
      for (final v in all)
        if (v.locale.toLowerCase().startsWith('en') &&
            !_novelty.contains(v.name) &&
            !v.id.contains('eloquence') &&
            !v.id.contains('speech.synthesis.voice'))
          v,
    ];
    int usFirst(VoiceOption v) => v.locale.toUpperCase().contains('US') ? 0 : 1;
    list.sort((a, b) {
      if (a.rank != b.rank) return b.rank - a.rank;
      if (usFirst(a) != usFirst(b)) return usFirst(a) - usFirst(b);
      return a.name.compareTo(b.name);
    });
    // Only cache a real answer, so a failed look is tried again later.
    if (list.isNotEmpty) _cache = list;
    return list;
  }

  /// The voice to read with: the one picked in Settings if it's still on
  /// the device, else the nicest one. Null if none can be found (the
  /// device's default voice is used then).
  static Future<VoiceOption?> chosen() async {
    final list = await english();
    if (list.isEmpty) return null;
    final id = AppSettings.voiceId.value;
    for (final v in list) {
      if (v.id == id) return v;
    }
    return list.first;
  }

  /// Forgets the list, so voices downloaded since are found. Called when
  /// the voice picker opens.
  static void refresh() => _cache = null;

  static Future<List<VoiceOption>> _fromDevice() async {
    final raw = await FlutterTts().getVoices;
    if (raw is! List) return const [];
    return [
      for (final v in raw)
        if (v is Map && v['name'] != null && v['locale'] != null)
          VoiceOption(
            id: (v['identifier'] ?? v['name']).toString(),
            name: v['name'].toString(),
            locale: v['locale'].toString(),
            quality: (v['quality'] ?? 'default').toString(),
          ),
    ];
  }
}
