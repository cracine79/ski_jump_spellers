import 'package:flutter/foundation.dart';

/// The skier's face in the corner of the screen. Each mood is one of the
/// portrait frames (portraits_1 … portraits_5 on the sprite sheet).
enum Mood {
  neutral(1),
  nervous(2), // Jumps coming up.
  excited(3), // Just got one right.
  dizzy(4), // Just crashed or stumbled.
  celebrating(5); // A streak of 5 or more, or the finish line.

  const Mood(this.portrait);

  /// Which portrait frame shows this mood.
  final int portrait;
}

/// Decides which face the skier pulls. No graphics: the game tells it what
/// happened, and the portrait on screen listens to it (it's a
/// [ChangeNotifier]) and swaps faces.
///
/// There are three layers, the first that applies wins:
///  1. a mood [hold] for good (the finish line)
///  2. a mood [flash]ed for a few seconds (after a landing or a crash)
///  3. the [background] mood (nervous while jumps approach, else neutral)
class Reaction extends ChangeNotifier {
  Mood _background = Mood.neutral;
  Mood? _flash;
  double _flashLeft = 0;
  Mood? _held;

  Mood get mood => _held ?? _flash ?? _background;

  /// The mood when nothing else is going on. Set every frame by the game.
  set background(Mood value) => _change(() => _background = value);

  /// Shows [value] for [seconds], then goes back to the background mood.
  void flash(Mood value, {double seconds = 2.5}) => _change(() {
    _flash = value;
    _flashLeft = seconds;
  });

  /// Shows [value] from now on (until the run ends).
  void hold(Mood value) => _change(() => _held = value);

  /// Counts down a flashed mood. Called every frame by the game.
  void update(double dt) {
    if (_flash == null) return;
    _flashLeft -= dt;
    if (_flashLeft <= 0) _change(() => _flash = null);
  }

  void _change(void Function() change) {
    final before = mood;
    change();
    if (mood != before) notifyListeners();
  }
}
