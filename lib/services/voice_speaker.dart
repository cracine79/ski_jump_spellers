import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

import '../logic/app_settings.dart';
import 'speech.dart';
import 'voice_clips.dart';
import 'voices.dart';

/// The game's voice: a recorded voice (see [RecordedVoice]) when one is
/// picked and has clips for the line, otherwise the phone's own voice
/// ([TtsSpeaker]), e.g. for words typed into a list.
class VoiceSpeaker implements Speaker {
  VoiceSpeaker({Speaker? fallback}) : _fallback = fallback ?? TtsSpeaker();

  /// The pause between a hype line and its word.
  static const Duration wordPause = Duration(milliseconds: 300);

  /// The longest one clip may take: if it never says it has finished,
  /// carry on anyway, so the game never gets stuck waiting.
  static const Duration longestClip = Duration(seconds: 8);

  final Speaker _fallback;
  AudioPlayer? _player;

  AudioPlayer get _audio =>
      _player ??= AudioPlayer()
        ..audioCache = AudioCache(prefix: 'assets/audio/voice/');

  /// Counts lines, so a line that was stopped doesn't carry on with its
  /// next clip.
  int _line = 0;

  /// The clips to play for [text], or null to use the phone's voice.
  @visibleForTesting
  static Future<List<String>?> plan(String text, {String? emphasize}) async {
    final voice = await VoiceClips.inUse(AppSettings.voiceId.value);
    if (voice == null) return null;
    final clips = await VoiceClips.load(voice);
    final files = clips.clipsFor(text, emphasize: emphasize);
    return files?.map((f) => '${voice.id}/$f').toList();
  }

  /// The name of the voice reading the words (null if it isn't known).
  static Future<String?> nameInUse() async {
    final recorded = await VoiceClips.inUse(AppSettings.voiceId.value);
    return recorded?.name ?? (await Voices.chosen())?.name;
  }

  @override
  Future<void> speak(String text, {String? emphasize}) async {
    final line = ++_line;
    final files = await plan(text, emphasize: emphasize);
    if (line != _line) return;
    if (files == null) {
      await _fallback.speak(text, emphasize: emphasize);
      return;
    }
    for (var i = 0; i < files.length; i++) {
      if (i > 0) await Future<void>.delayed(wordPause);
      if (line != _line) return;
      await _play(files[i]);
      if (line != _line) return;
    }
  }

  /// Finishes when the clip playing now ends or is stopped.
  Completer<void>? _playing;

  /// Plays one clip and waits for it to finish (or be stopped).
  Future<void> _play(String file) async {
    final player = _audio;
    final playing = _playing = Completer<void>();
    final ended = player.onPlayerComplete.first.then((_) {
      if (!playing.isCompleted) playing.complete();
    });
    unawaited(ended.catchError((Object _) {}));
    try {
      await player.play(AssetSource(file));
      await playing.future.timeout(longestClip);
    } on Object {
      // A missing or broken clip: skip it rather than stop the game.
    }
  }

  @override
  Future<void> stop() async {
    _line++;
    final playing = _playing;
    if (playing != null && !playing.isCompleted) playing.complete();
    await Future.wait([
      if (_player != null) _player!.stop().catchError((Object _) {}),
      _fallback.stop(),
    ]);
  }
}
