import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';

import '../logic/app_settings.dart';

/// The cheerful background music: one track looping, from
/// assets/audio/music/theme.m4a (see docs/sounds.md for where it
/// came from).
///
/// On or off with [AppSettings.musicOn] (saved on the device). Quieter
/// during a game, so the voice reading the words is easy to hear. Pauses
/// by itself when the app goes into the background.
///
/// If the music file isn't there (yet), it simply stays quiet.
abstract final class Music {
  static const String file = 'music/theme.m4a';

  /// Loudness on the menus and during a game (1 = full).
  static const double menuVolume = 0.35;
  static const double gameVolume = 0.12;

  /// Widget tests have no speakers: stay quiet there.
  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');

  static bool _inGame = false;
  static bool _loaded = false; // The track is loaded in the player.
  static bool _missing = false; // No music file: stop trying.

  /// Starts the music (if it's on), and follows the setting from then on.
  /// Call once when the app starts, after [AppSettings.load].
  static Future<void> start() async {
    if (_inTest) return;
    AppSettings.musicOn.addListener(_apply);
    await _apply();
  }

  /// A game started ([on] true) or ended: quieter during the game.
  static Future<void> setInGame(bool on) async {
    _inGame = on;
    if (_inTest || !_loaded) return;
    try {
      await FlameAudio.bgm.audioPlayer.setVolume(_volume);
    } catch (_) {
      // Music must never get in the way of the game.
    }
  }

  static double get _volume => _inGame ? gameVolume : menuVolume;

  /// Plays or pauses to match the setting.
  static Future<void> _apply() async {
    if (_missing) return;
    try {
      if (!AppSettings.musicOn.value) {
        if (_loaded) await FlameAudio.bgm.pause();
        return;
      }
      if (!_loaded) {
        await FlameAudio.bgm.initialize();
        await FlameAudio.bgm.play(file, volume: _volume);
        _loaded = true;
      } else {
        await FlameAudio.bgm.audioPlayer.setVolume(_volume);
        await FlameAudio.bgm.resume();
      }
    } catch (_) {
      _missing = true; // No music file yet: stay quiet.
    }
  }
}
