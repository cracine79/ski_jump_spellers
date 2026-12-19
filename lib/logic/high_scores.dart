import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A high score board: runs of [minWords] to [maxWords] words, so a
/// short course isn't up against a long one.
enum ScoreBoard {
  short('Short', 5, 9),
  medium('Medium', 10, 14),
  long('Long', 15, 20);

  const ScoreBoard(this.title, this.minWords, this.maxWords);

  final String title;
  final int minWords, maxWords;

  /// "5–9 words".
  String get wordsText => '$minWords–$maxWords words';

  /// The board for a course of [words] words (anything outside 5 to 20
  /// goes on the nearest board).
  static ScoreBoard forWords(int words) {
    if (words < medium.minWords) return short;
    if (words < long.minWords) return medium;
    return long;
  }
}

/// One run on a high score board.
class HighScore {
  const HighScore({
    required this.score,
    required this.words,
    required this.characterId,
    required this.date,
    this.stars = 0,
    this.initials = '',
  });

  final int score;

  /// Words in the course.
  final int words;

  /// Who was skiing.
  final String characterId;
  final DateTime date;

  /// Stars the run earned (0 to 3).
  final int stars;

  /// The player's 1 to 3 letters, like "CJR" ('' if they skipped).
  final String initials;

  /// The same run, with [initials].
  HighScore withInitials(String initials) => HighScore(
    score: score,
    words: words,
    characterId: characterId,
    date: date,
    stars: stars,
    initials: initials,
  );

  /// The same run as [other] (same moment, same score).
  bool sameRun(HighScore other) =>
      other.date == date && other.score == score && other.words == words;

  ScoreBoard get board => ScoreBoard.forWords(words);

  Map<String, dynamic> toJson() => {
    'score': score,
    'words': words,
    'character': characterId,
    'date': date.toIso8601String(),
    'stars': stars,
    'initials': initials,
  };

  static HighScore? fromJson(Object? json) {
    if (json is! Map) return null;
    final score = json['score'], words = json['words'];
    final date = DateTime.tryParse('${json['date']}');
    if (score is! num || words is! num || date == null) return null;
    return HighScore(
      score: score.toInt(),
      words: words.toInt(),
      characterId: '${json['character'] ?? ''}',
      date: date,
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      initials: Initials.clean('${json['initials'] ?? ''}'),
    );
  }
}

/// Where the high scores are kept, and the last initials entered (so
/// they're filled in next time).
abstract interface class HighScoreStore {
  Future<List<HighScore>> load();
  Future<void> save(List<HighScore> scores);

  Future<String> lastInitials();
  Future<void> saveLastInitials(String initials);
}

/// Saves on the device with shared_preferences.
class DeviceHighScoreStore implements HighScoreStore {
  /// Bump the "v1" if the saved format ever changes.
  static const String key = 'high_scores_v1';
  static const String initialsKey = 'last_initials_v1';

  @override
  Future<String> lastInitials() async {
    final prefs = await SharedPreferences.getInstance();
    return Initials.clean(prefs.getString(initialsKey) ?? '');
  }

  @override
  Future<void> saveLastInitials(String initials) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(initialsKey, initials);
  }

  @override
  Future<List<HighScore>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list.map(HighScore.fromJson).whereType<HighScore>().toList();
    } on FormatException {
      return [];
    }
  }

  @override
  Future<void> save(List<HighScore> scores) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode([for (final s in scores) s.toJson()]),
    );
  }
}

/// Keeps the scores in memory. Handy for tests.
class MemoryHighScoreStore implements HighScoreStore {
  MemoryHighScoreStore([List<HighScore>? scores, this._initials = ''])
    : _scores = [...?scores];

  final List<HighScore> _scores;
  String _initials;

  @override
  Future<String> lastInitials() async => _initials;

  @override
  Future<void> saveLastInitials(String initials) async => _initials = initials;

  @override
  Future<List<HighScore>> load() async => [..._scores];

  @override
  Future<void> save(List<HighScore> scores) async => _scores
    ..clear()
    ..addAll(scores);
}

/// The top scores on each board.
abstract final class HighScores {
  /// How many places each board has.
  static const int places = 5;

  /// [scores]' top [places] on [board], best first. A tie goes to the
  /// one that got there first.
  static List<HighScore> top(List<HighScore> scores, ScoreBoard board) {
    final mine = scores.where((s) => s.board == board).toList()
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0 ? byScore : a.date.compareTo(b.date);
      });
    return mine.take(places).toList();
  }

  /// Adds [run] if it makes its board's top [places], and saves. Returns
  /// its place on the board (1 = best), or null if it didn't make it
  /// (or scored nothing).
  static Future<int?> add(HighScoreStore store, HighScore run) async {
    if (run.score <= 0) return null;
    final scores = await store.load();
    final board = top([...scores, run], run.board);
    final place = board.indexOf(run);
    if (place < 0) return null;
    // Keep only each board's top places.
    final kept = [
      for (final b in ScoreBoard.values)
        ...top(b == run.board ? [...scores, run] : scores, b),
    ];
    await store.save(kept);
    return place + 1;
  }

  /// Puts [initials] on [run] (if it's still on its board), and
  /// remembers them for next time.
  static Future<void> setInitials(
    HighScoreStore store,
    HighScore run,
    String initials,
  ) async {
    final scores = await store.load();
    await store.save([
      for (final s in scores) s.sameRun(run) ? s.withInitials(initials) : s,
    ]);
    await store.saveLastInitials(initials);
  }
}

/// One to three letters for the high score board.
abstract final class Initials {
  /// The most letters.
  static const int length = 3;

  /// Letters only, upper case, at most 3.
  static String clean(String text) {
    final letters = text.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
    return letters.length > length ? letters.substring(0, length) : letters;
  }

  /// Rude three-letter words that can't be used (this matters most once
  /// scores go on a world board).
  static const Set<String> _blocked = {
    'ASS', 'FUK', 'FUC', 'FCK', 'FUQ', 'FKU', 'SEX', 'TIT', 'DIK', 'DIC', //
    'CUM', 'FAG', 'NIG', 'KKK', 'WTF', 'XXX', 'SUK', 'COK', 'KOK', 'JIZ', //
    'HOR', 'HOE', 'VAG', 'CNT', 'KUM', 'FAP', 'NAZ', 'SHT', 'DMN', 'NGR', //
  };

  /// True for 1 to 3 letters that aren't on the blocked list.
  static bool isAllowed(String initials) =>
      initials.isNotEmpty &&
      initials.length <= length &&
      clean(initials) == initials &&
      !_blocked.contains(initials);
}
