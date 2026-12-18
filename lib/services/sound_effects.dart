import 'dart:io' show Platform;

import 'package:flame_audio/flame_audio.dart';

import '../logic/app_settings.dart';

/// The sounds for landing in a hazard after a wrong answer.
enum HazardSound {
  /// Bumping over moguls.
  bounce,

  /// Landing in deep powder.
  poof,

  /// Bouncing off hay bales.
  boing,

  /// Crashing through bushes or a fence.
  rustle,

  /// Spinning out on ice.
  swish,
}

/// The game's sound effects. An interface, so tests can use a silent fake.
abstract interface class SoundEffects {
  /// Loads the sounds so the first play has no delay.
  Future<void> preload();

  /// The rising "whoosh" when a jump is announced.
  Future<void> whoosh();

  /// The crowd cheering as the skier crosses the finish line.
  Future<void> cheer();

  /// A light "ting" for picking up a snowflake. [step] counts the
  /// snowflakes picked up in a row (0 = the first), and each step is a
  /// little higher, up to [chimeSteps] - 1.
  Future<void> chime(int step);

  /// A soft "bonk" for bumping into an obstacle.
  Future<void> bonk();

  /// The sound for landing in a hazard (see [HazardSound]).
  Future<void> hazard(HazardSound sound);

  /// How many different chime pitches there are.
  static const int chimeSteps = 8;
}

/// Real sound effects, played from assets/audio/. Silent when sound is
/// turned off in Settings ([AppSettings.soundOn]).
///
/// whoosh.wav, cheer.wav, bonk.wav and chime_0.wav … chime_7.wav are made by the
/// scripts in tool/.
class GameSounds implements SoundEffects {
  static const _whoosh = 'whoosh.wav';
  static const _cheer = 'cheer.wav';
  static const _bonk = 'bonk.wav';
  static String _hazardFile(HazardSound s) => '${s.name}.wav';
  static final Map<HazardSound, AudioPool> _hazardPools = {};
  static final _chimes = [
    for (var i = 0; i < SoundEffects.chimeSteps; i++) 'chime_$i.wav',
  ];

  // The sounds played often, mid-game (bonk and chimes), come from pools:
  // a few audio players made once, while the game loads, and reused.
  // They're kept for as long as the app runs, shared by every game.
  //
  // Making a new audio player holds up the screen for a moment. A pool
  // quietly makes a new one whenever all of its players are busy, which
  // froze the game when lots of snowflakes were picked up at once (after
  // a hit, catching the loose ones). So chimes never ask a pool for more
  // players than it has: see chime().
  static AudioPool? _bonkPool;
  static final Map<int, AudioPool> _chimePools = {};
  static Future<void>? _pooling;

  /// Players made in advance for each chime pitch.
  static const int _playersPerChime = 2;

  /// How long a chime sound lasts (the player is busy until then).
  static const Duration _chimeLength = Duration(milliseconds: 460);

  /// Chimes closer together than this are skipped: they'd blur into one
  /// anyway.
  static const Duration _chimeGap = Duration(milliseconds: 90);

  static DateTime _lastChime = DateTime(2000);
  static final Map<int, List<DateTime>> _chimesPlaying = {};

  @override
  Future<void> preload() async {
    // Mix with the speaking voice instead of interrupting it.
    await AudioPlayer.global.setAudioContext(
      AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
    );
    await FlameAudio.audioCache.loadAll([
      _whoosh,
      _cheer,
      _bonk,
      ..._chimes,
      for (final s in HazardSound.values) _hazardFile(s),
    ]);
    await (_pooling ??= _makePools());
  }

  static Future<void> _makePools() async {
    _bonkPool = await FlameAudio.createPool(
      _bonk,
      minPlayers: 2,
      maxPlayers: 3,
    );
    // One player each: a hazard sound plays once per wrong landing.
    for (final s in HazardSound.values) {
      _hazardPools[s] = await FlameAudio.createPool(
        _hazardFile(s),
        minPlayers: 1,
        maxPlayers: 1,
      );
    }
    for (var i = 0; i < _chimes.length; i++) {
      _chimePools[i] = await FlameAudio.createPool(
        _chimes[i],
        minPlayers: _playersPerChime,
        maxPlayers: _playersPerChime,
      );
    }
  }

  @override
  Future<void> whoosh() async {
    if (!AppSettings.soundOn.value) return;
    await FlameAudio.play(_whoosh, volume: 0.8);
  }

  @override
  Future<void> cheer() async {
    if (!AppSettings.soundOn.value) return;
    await FlameAudio.play(_cheer, volume: 0.9);
  }

  @override
  Future<void> bonk() async {
    if (!AppSettings.soundOn.value) return;
    final pool = _bonkPool;
    // (Only if the pools aren't ready yet: play it the slower way.)
    pool == null
        ? await FlameAudio.play(_bonk, volume: 0.7)
        : await pool.start(volume: 0.7);
  }

  @override
  Future<void> hazard(HazardSound sound) async {
    if (!AppSettings.soundOn.value) return;
    final pool = _hazardPools[sound];
    if (pool == null) return; // Not loaded yet: stay quiet.
    await pool.start(volume: 0.8);
  }

  @override
  Future<void> chime(int step) async {
    if (!AppSettings.soundOn.value) return;
    final index = step.clamp(0, SoundEffects.chimeSteps - 1);
    final pool = _chimePools[index];
    if (pool == null) return; // Not loaded yet: stay quiet.

    // Skip it if one just played, or if this pitch's players are all
    // still busy (rather than let the pool make a new player).
    final now = DateTime.now();
    if (now.difference(_lastChime) < _chimeGap) return;
    final playing = _chimesPlaying.putIfAbsent(index, () => [])
      ..removeWhere((started) => now.difference(started) > _chimeLength);
    if (playing.length >= _playersPerChime) return;
    playing.add(now);
    _lastChime = now;
    await pool.start(volume: 0.6);
  }
}

/// Sounds for the menus (outside the game).
abstract final class MenuSounds {
  /// Widget tests have no speakers: stay quiet there.
  static final bool _inTest = Platform.environment.containsKey('FLUTTER_TEST');

  /// A soft "boop" for pressing a button (made by tool/generate_tap.py).
  static Future<void> tap() async {
    if (_inTest || !AppSettings.soundOn.value) return;
    try {
      await FlameAudio.play('tap.wav', volume: 0.7);
    } catch (_) {
      // A missing sound must never stop a button from working.
    }
  }
}
