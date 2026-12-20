import 'dart:convert';

import 'package:flutter/services.dart';

/// A voice recorded ahead of time (by tools/build_voice.py), whose clips
/// come with the app in assets/audio/voice/[id]/.
class RecordedVoice {
  const RecordedVoice(this.id, this.name, this.about);

  /// The folder name, e.g. "aoede".
  final String id;
  final String name;

  /// A few words about how it sounds.
  final String about;

  /// The id saved in [AppSettings.voiceId] when this voice is picked.
  String get settingId => '$prefix$id';

  static const String prefix = 'recorded:';

  /// The recorded voices, the first being the one used until another
  /// voice is picked. Named after the skiers; the ids are the Google
  /// voices they were recorded with (Aoede and Rasalgethi), which are
  /// saved on devices and are the clips' folder names, so they stay.
  static const List<RecordedVoice> all = [
    RecordedVoice('aoede', 'Ruby', 'Cheerful and clear'),
    RecordedVoice('rasalgethi', 'Zack', 'Deep and friendly'),
  ];

  /// The recorded voice for a saved [settingId], or null if it's a phone
  /// voice. An empty id (nothing picked yet) means the first one.
  static RecordedVoice? forSetting(String settingId) {
    if (settingId.isEmpty) return all.first;
    for (final v in all) {
      if (v.settingId == settingId) return v;
    }
    return null;
  }
}

/// Which clip says what, for one recorded voice (its manifest.json).
///
/// The hype line ("Gnarly jump coming up! Spell {word}!") is two clips:
/// the line up to the word, then the word on its own (recorded louder).
/// Sentences are one clip each.
class VoiceClips {
  const VoiceClips({
    this.hype = const {},
    this.words = const {},
    this.lines = const {},
  });

  /// No clips at all: everything falls back to the phone's voice.
  static const VoiceClips none = VoiceClips();

  /// Hype line (with "{word}" in it) → clip of it up to the word.
  final Map<String, String> hype;

  /// Word (lower case) → clip of the word on its own.
  final Map<String, String> words;

  /// Whole line (a sentence) → its clip.
  final Map<String, String> lines;

  bool get isEmpty => hype.isEmpty && words.isEmpty && lines.isEmpty;

  factory VoiceClips.fromJson(Map<String, dynamic> json) {
    Map<String, String> read(String key) =>
        Map<String, String>.from(json[key] as Map? ?? const {});
    return VoiceClips(
      hype: read('hype'),
      words: read('words'),
      lines: read('lines'),
    );
  }

  /// The clips that say [text] (whose spelling word is [emphasize]), in
  /// order, or null if it can't be said with clips. (Then the phone's
  /// voice says the whole line, so one line never mixes two voices.)
  List<String>? clipsFor(String text, {String? emphasize}) {
    final line = lines[text];
    if (line != null) return [line];

    final word = (emphasize ?? _bare(text)).trim().toLowerCase();
    final wordClip = words[word];
    if (wordClip == null) return null;

    // Just the word ("whale", "Whale!").
    if (_bare(text).toLowerCase() == word) return [wordClip];

    // A hype line with the word in it.
    if (emphasize != null) {
      for (final MapEntry(key: template, value: clip) in hype.entries) {
        if (template.replaceAll('{word}', emphasize) == text) {
          return [clip, wordClip];
        }
      }
    }
    return null;
  }

  /// [text] without spaces or ! ? . , around it.
  static String _bare(String text) =>
      text.trim().replaceAll(RegExp(r'^[!?.,\s]+|[!?.,\s]+$'), '');

  static final Map<String, Future<VoiceClips>> _loaded = {};

  /// Reads a voice's clips. Tests can swap in their own.
  static Future<VoiceClips> Function(RecordedVoice voice) loader = _read;

  /// The clips for [voice] (none if it hasn't been recorded). Loaded once.
  static Future<VoiceClips> load(RecordedVoice voice) =>
      _loaded[voice.id] ??= loader(voice);

  /// Forgets the loaded clips (for tests, after changing [loader]).
  static void reset() => _loaded.clear();

  /// The recorded voice in use: the one picked (or the first, if nothing
  /// is picked yet), as long as it has clips. Null means a phone voice.
  static Future<RecordedVoice?> inUse(String settingId) async {
    final voice = RecordedVoice.forSetting(settingId);
    if (voice == null || (await load(voice)).isEmpty) return null;
    return voice;
  }

  static Future<VoiceClips> _read(RecordedVoice voice) async {
    try {
      final text = await rootBundle.loadString(
        'assets/audio/voice/${voice.id}/manifest.json',
      );
      return VoiceClips.fromJson(jsonDecode(text) as Map<String, dynamic>);
    } on Object {
      return none; // Not recorded yet, or a damaged file.
    }
  }
}
