import 'dart:math';

import '../models/spelling_word.dart';

/// One jump in a round: which lane it's in, and the letters on its sign.
class JumpOption {
  const JumpOption({
    required this.lane,
    required this.letters,
    required this.isCorrect,
  });

  /// 0 = left, 1 = middle, 2 = right.
  final int lane;

  /// The letter option on the sign, e.g. "kn". Fills the gap in the word.
  final String letters;

  final bool isCorrect;
}

/// The set of jumps for one word: one per lane, the right letters and two
/// wrong ones, shuffled into random lanes.
class JumpRound {
  JumpRound._(this.word, this.options, this.closedLanes);

  /// Builds a fresh round. The order of the options is random every time.
  ///
  /// Every word should have 3 options. If one ever has fewer, the spare
  /// lanes are listed in [closedLanes]: the game puts a snow fence there
  /// and never lets the skier take off in them.
  factory JumpRound.create(
    SpellingWord word, {
    Random? random,
    int laneCount = 3,
  }) {
    final rng = random ?? Random();
    final wrong =
        word.game.options.where((o) => o != word.game.missing).toSet().toList()
          ..shuffle(rng);
    final letters = [word.game.missing, ...wrong.take(laneCount - 1)]
      ..shuffle(rng);

    final lanes = List.generate(laneCount, (i) => i)..shuffle(rng);
    final used = lanes.take(letters.length).toList()..sort();

    return JumpRound._(
      word,
      [
        for (var i = 0; i < letters.length; i++)
          JumpOption(
            lane: used[i],
            letters: letters[i],
            isCorrect: letters[i] == word.game.missing,
          ),
      ],
      [
        for (var lane = 0; lane < laneCount; lane++)
          if (!used.contains(lane)) lane,
      ],
    );
  }

  final SpellingWord word;
  final List<JumpOption> options;

  /// Lanes with no jump (only if the word has fewer than 3 options).
  final List<int> closedLanes;

  /// The open lane nearest to [lane] (itself if it has a jump).
  int nearestOpenLane(int lane) {
    if (!closedLanes.contains(lane)) return lane;
    final open = options.map((o) => o.lane).toList()
      ..sort((a, b) => (a - lane).abs().compareTo((b - lane).abs()));
    return open.first;
  }
}
