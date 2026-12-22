import 'dart:async';

import 'package:ski_jump_spellers/services/sound_effects.dart';
import 'package:ski_jump_spellers/services/speech.dart';

/// A pretend voice: records everything it's asked to say.
///
/// Normally each line "finishes" straight away. Set [hold] to true to make
/// speech wait until [finishCurrent] is called.
class FakeSpeaker implements Speaker {
  final List<String> spoken = [];
  int stops = 0;
  bool hold = false;
  Completer<void>? _current;

  /// If set, each line takes this long to say (like a real voice).
  Duration? delay;

  /// The word to emphasize, for each line in [spoken].
  final List<String?> emphasized = [];

  @override
  Future<void> speak(String text, {String? emphasize}) {
    spoken.add(text);
    emphasized.add(emphasize);
    if (delay != null && !hold) return Future<void>.delayed(delay!);
    if (!hold) return Future.value();
    _current = Completer<void>();
    return _current!.future;
  }

  void finishCurrent() => _current?.complete();

  @override
  Future<void> stop() async {
    stops++;
  }

  /// Each line takes [delay] (none, if not set).
  @override
  Future<Duration?> lengthOf(String text, {String? emphasize}) async =>
      delay ?? Duration.zero;
}

/// Silent sound effects that count how often each one was played.
class FakeSounds implements SoundEffects {
  int whooshes = 0;
  int cheers = 0;

  /// The step of every chime played, in order.
  final List<int> chimes = [];
  int bonks = 0;

  /// Every hazard sound played, in order.
  final List<HazardSound> hazards = [];
  int swooshes = 0;
  int takeoffs = 0;
  int corrects = 0;

  /// Every wipeout, in order: true if it had its own poof.
  final List<bool> wipeouts = [];

  @override
  Future<void> preload() async {}

  int fireworks = 0;
  int fanfares = 0;

  @override
  Future<void> firework() async => fireworks++;

  @override
  Future<void> finishFanfare() async => fanfares++;

  @override
  Future<void> whoosh() async => whooshes++;

  @override
  Future<void> cheer() async => cheers++;

  @override
  Future<void> chime(int step) async => chimes.add(step);

  @override
  Future<void> bonk() async => bonks++;

  @override
  Future<void> hazard(HazardSound sound) async => hazards.add(sound);

  @override
  Future<void> swoosh() async => swooshes++;

  @override
  Future<void> takeoff() async => takeoffs++;

  @override
  Future<void> correct() async => corrects++;

  @override
  Future<void> wipeout({bool poof = true}) async => wipeouts.add(poof);
}
