import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../logic/app_settings.dart';
import 'voices.dart';

/// Something that can say things out loud.
///
/// The game only talks to this interface, so tests can swap in a fake
/// that just records what would have been said.
abstract interface class Speaker {
  /// Says [text] and completes when it has finished speaking. If
  /// [emphasize] (the spelling word) is in [text], it's said a little
  /// slower and louder than the rest.
  Future<void> speak(String text, {String? emphasize});

  /// Stops speaking straight away.
  Future<void> stop();

  /// About how long saying [text] takes, if known (null if not: the
  /// caller guesses from its length).
  Future<Duration?> lengthOf(String text, {String? emphasize});
}

/// The real voice, using the device's built-in text-to-speech, with the
/// voice picked in Settings (or the nicest one on the device: see
/// [Voices]).
class TtsSpeaker implements Speaker {
  /// 0.5 is normal speed on both iOS and Android, so this is slower:
  /// clear for children, without sounding robotic.
  static const double speechRate = 0.40;

  /// The spelling word is said slower still, and louder than the rest
  /// (the rest is a bit quieter, as the voice can't go above full
  /// volume).
  static const double wordRate = 0.32;
  static const double wordVolume = 1.0;
  static const double otherVolume = 0.75;

  final FlutterTts _tts = FlutterTts();
  late final Future<void> _ready = _setUp();

  /// The [AppSettings.voiceId] the voice was last set from (null: not yet).
  String? _voiceFor;

  Future<void> _setUp() async {
    // Make speak() wait until the speech is finished.
    await _tts.awaitSpeakCompletion(true);
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(speechRate);
    await _tts.setPitch(1.05); // A touch brighter and friendlier.
    await _tts.setVolume(otherVolume);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Play even with the silent switch on, and mix with sound effects
      // instead of stopping them.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
      ]);
    }
  }

  /// Switches to the chosen voice if it changed since the last time.
  Future<void> _useChosenVoice() async {
    final id = AppSettings.voiceId.value;
    if (_voiceFor == id) return;
    _voiceFor = id;
    try {
      final voice = await Voices.chosen();
      if (voice != null) await _tts.setVoice(voice.toMap());
    } catch (_) {
      // Keep the default voice: the words must always be read.
    }
  }

  /// Counts lines, so a line that was stopped doesn't carry on with its
  /// next part.
  int _line = 0;

  @override
  Future<void> speak(String text, {String? emphasize}) async {
    await _ready;
    await _useChosenVoice();
    final line = ++_line;
    final parts = SpeechPart.split(text, emphasize);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // One line, with the word marked up to be slower and louder. (Said
      // as separate pieces, iOS left long silences between them.)
      await _say(SpeechPart.ssml(parts), spoken: text);
      return;
    }
    for (final part in parts) {
      if (line != _line) return;
      await _tts.setSpeechRate(part.emphasized ? wordRate : speechRate);
      await _tts.setVolume(part.emphasized ? wordVolume : otherVolume);
      if (line != _line) return;
      await _say(part.text, spoken: part.text);
    }
  }

  /// Says [text] ([spoken] is the words in it, without any markup). If
  /// the voice never says it has finished, carries on anyway, a little
  /// after the words should have ended: the game must never get stuck
  /// waiting for it.
  Future<void> _say(String text, {required String spoken}) =>
      _tts.speak(text).timeout(longest(spoken), onTimeout: () => null);

  /// The longest [spoken] could take to say: about twice as long as it
  /// should, plus a second.
  @visibleForTesting
  static Duration longest(String spoken) =>
      Duration(milliseconds: 1000 + spoken.length * 130);

  @override
  Future<void> stop() async {
    _line++;
    await _ready;
    await _tts.stop();
  }

  /// Unknown: the phone's voice can't say in advance.
  @override
  Future<Duration?> lengthOf(String text, {String? emphasize}) async => null;
}

/// A piece of a line to say: either the spelling word (said slower and
/// louder) or the words around it.
class SpeechPart {
  const SpeechPart(this.text, {this.emphasized = false});

  final String text;
  final bool emphasized;

  /// Splits [text] around the first time [word] appears in it (as a whole
  /// word, any capitals, also with -s, -es, -ed or -ing on the end, and
  /// keeping any ! ? . , right after it). Bits with no letters are
  /// dropped. If [word] isn't there, the whole line is one plain part.
  static List<SpeechPart> split(String text, String? word) {
    if (word == null || word.trim().isEmpty) return [SpeechPart(text)];
    final match = RegExp(
      '\\b${RegExp.escape(word.trim())}(?:s|es|ed|ing)?\\b[!?.,]*',
      caseSensitive: false,
    ).firstMatch(text);
    if (match == null) return [SpeechPart(text)];
    final hasLetters = RegExp(r'[A-Za-z0-9]');
    final before = text.substring(0, match.start).trim();
    final after = text.substring(match.end).trim();
    return [
      if (hasLetters.hasMatch(before)) SpeechPart(before),
      SpeechPart(match.group(0)!, emphasized: true),
      if (hasLetters.hasMatch(after)) SpeechPart(after),
    ];
  }

  /// [parts] as one line of SSML for iOS: the line at [lineRate] and a
  /// bit quieter, the spelling word slower ([wordRate]) at full volume.
  /// (iOS ignores the usual speed and volume settings for SSML, so they're
  /// set here. 85% and 70% sound like speeds 0.40 and 0.32 of the plain
  /// voice.)
  static String ssml(List<SpeechPart> parts) {
    const lineRate = '85%';
    const wordRate = '70%';
    final body = parts
        .map(
          (part) => part.emphasized
              ? '<prosody rate="$wordRate" volume="+0dB">${_escape(part.text)}</prosody>'
              : '<prosody rate="$lineRate" volume="-2.5dB">${_escape(part.text)}</prosody>',
        )
        .join(' ');
    return '<speak>$body</speak>';
  }

  static String _escape(String text) => text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  @override
  bool operator ==(Object other) =>
      other is SpeechPart &&
      other.text == text &&
      other.emphasized == emphasized;

  @override
  int get hashCode => Object.hash(text, emphasized);

  @override
  String toString() => emphasized ? '*$text*' : text;
}
