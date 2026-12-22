import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/spelling_word.dart';

// ─────────────────────────────────────────────────────────────────────
// The word manager decides WHICH word comes next, and remembers how the
// player did with each one. It has no graphics in it at all.
//
// The main pieces in this file:
//
//   AnswerRecord   one answer: which word, right or wrong, what they
//                  picked, how long it took
//   WordStats      a word's history: times seen, times wrong, last seen
//   WordStatsStore where WordStats are saved (on the device, or in memory
//                  for tests)
//   WordManager    puts it all together
// ─────────────────────────────────────────────────────────────────────

/// One answer the player gave during this run.
class AnswerRecord {
  const AnswerRecord({
    required this.word,
    required this.correct,
    required this.chosen,
    required this.timeTaken,
    required this.answeredAt,
  });

  /// The word that was being spelled, e.g. "knife".
  final String word;

  /// Whether they picked the right letters.
  final bool correct;

  /// The letters they picked, e.g. "gn". Null if they skied past every
  /// jump (went down a lane with no jump in it).
  final String? chosen;

  /// From the gapped word appearing to the skier taking off.
  final Duration timeTaken;

  /// When they answered.
  final DateTime answeredAt;
}

/// Everything we remember about one word, across all runs.
///
/// This is what gets saved on the device. Later it can drive spaced
/// repetition (bring words back after growing gaps of time) and a
/// "trouble words" list.
class WordStats {
  WordStats({
    required this.word,
    this.timesSeen = 0,
    this.timesWrong = 0,
    this.lastSeen,
    this.lastWrong,
    this.streak = 0,
    this.streakRun,
    bool everMastered = false,
  }) : _everMastered = everMastered || streak >= masteredAfter;

  final String word;

  /// How many times it has been answered (right or wrong).
  int timesSeen;

  /// How many of those answers were wrong.
  int timesWrong;

  /// When it was last answered.
  DateTime? lastSeen;

  /// When it was last answered wrongly.
  DateTime? lastWrong;

  int get timesRight => timesSeen - timesWrong;

  /// Runs in a row with the word right (only its first right answer in a
  /// run counts). A wrong answer starts it again from 0.
  int streak;

  /// The run whose right answer was last counted in [streak] (see
  /// [WordManager.runId]), or null.
  int? streakRun;

  /// How many runs in a row it takes to master a word.
  static const int masteredAfter = 2;

  /// Right in [masteredAfter] runs in a row: the player knows this word.
  bool get mastered => streak >= masteredAfter;

  /// Mastered at some point, even if it was missed since. Badges count
  /// these, so badge progress never goes backwards (the word still comes
  /// back for practice once it's missed).
  bool get everMastered => _everMastered;
  bool _everMastered;

  /// Right in one run, one more to master it.
  bool get halfway => streak > 0 && !mastered;

  // ── Saving and loading ──────────────────────────────────────────
  // Dates are saved as text like "2026-12-17T10:30:00.000".

  Map<String, dynamic> toJson() => {
    'word': word,
    'timesSeen': timesSeen,
    'timesWrong': timesWrong,
    'lastSeen': lastSeen?.toIso8601String(),
    'lastWrong': lastWrong?.toIso8601String(),
    'streak': streak,
    'streakRun': streakRun,
    'everMastered': everMastered,
  };

  factory WordStats.fromJson(Map<String, dynamic> json) => WordStats(
    word: json['word'] as String,
    timesSeen: json['timesSeen'] as int? ?? 0,
    timesWrong: json['timesWrong'] as int? ?? 0,
    lastSeen: DateTime.tryParse(json['lastSeen'] as String? ?? ''),
    lastWrong: DateTime.tryParse(json['lastWrong'] as String? ?? ''),
    streak: json['streak'] as int? ?? 0,
    streakRun: json['streakRun'] as int?,
    everMastered: json['everMastered'] as bool? ?? false,
  );
}

/// Somewhere to keep [WordStats] between runs.
///
/// It's an "interface" (a list of methods with no code), so the game
/// doesn't care where the stats actually go. The app uses
/// [DeviceWordStatsStore]; tests use [MemoryWordStatsStore].
abstract interface class WordStatsStore {
  Future<Map<String, WordStats>> load();
  Future<void> save(Map<String, WordStats> stats);
}

/// Saves the stats on the phone or tablet, using the shared_preferences
/// package (a small key–value store that survives closing the app).
///
/// All the stats are turned into one JSON text and saved under one key.
class DeviceWordStatsStore implements WordStatsStore {
  /// Bump the "v1" if the saved format ever changes.
  static const String key = 'word_stats_v1';

  @override
  Future<Map<String, WordStats>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final text = prefs.getString(key);
    if (text == null) return {}; // First time playing.
    try {
      final list = jsonDecode(text) as List<dynamic>;
      final stats = list.map(
        (e) => WordStats.fromJson(e as Map<String, dynamic>),
      );
      return {for (final s in stats) s.word: s};
    } on FormatException {
      return {}; // Damaged data: start fresh rather than crash.
    }
  }

  @override
  Future<void> save(Map<String, WordStats> stats) async {
    final prefs = await SharedPreferences.getInstance();
    final list = [for (final s in stats.values) s.toJson()];
    await prefs.setString(key, jsonEncode(list));
  }
}

/// Keeps the stats in memory only (forgotten when the app closes).
/// Handy for tests.
class MemoryWordStatsStore implements WordStatsStore {
  Map<String, WordStats> saved = {};
  int saves = 0;

  @override
  Future<Map<String, WordStats>> load() async => {
    for (final e in saved.entries) e.key: WordStats.fromJson(e.value.toJson()),
  };

  @override
  Future<void> save(Map<String, WordStats> stats) async {
    saves++;
    saved = {
      for (final e in stats.entries)
        e.key: WordStats.fromJson(e.value.toJson()),
    };
  }
}

/// Chooses the next word and keeps score of every answer.
///
/// How the next word is chosen:
///  1. A word missed earlier comes back once [retryAfter] other words
///     have been played, so the player gets another go while it's fresh.
///  2. Otherwise, the next word from the "queue": every word, the ones
///     not yet mastered first (see [WordStats.mastered]), then the ones
///     not played for the longest time (never-played words before all of
///     them; ties in random order). So every run brings different
///     words, and over a few runs every word in the list comes up.
///     Words to practise come back first: words missed the last time
///     they were played ("trouble words", at most [troublePerGroup] in
///     each group), then words right once in an earlier run and one more
///     run from mastered ("halfway words", oldest first), up to
///     [reviewPerGroup] in each group of [rampSize] all told. So words
///     come back soon enough to be mastered, but every group still has
///     new words. Each group is then put easiest first, so a course still
///     warms up gently. Mastered words wait until every other word has
///     had a turn.
///  3. If a course needs more words than the list has, the queue runs out
///     and is refilled: words missed this run first (most-missed first),
///     then the rest again, in the same order as above.
///  4. The same word never comes up twice in a row.
///
/// How answers are recorded:
///  - Call [wordShown] when the gapped word appears (starts the timer).
///  - Call [recordAnswer] when the player jumps.
///  Every answer goes into [answers] (this run only), and the word's
///  [WordStats] are updated and saved on the device.
class WordManager {
  WordManager(
    List<SpellingWord> words, {
    WordStatsStore? store,
    this.retryAfter = 3,
    Random? random,
    DateTime Function()? clock,
  }) : assert(words.isNotEmpty),
       _words = List.unmodifiable(words),
       _store = store ?? MemoryWordStatsStore(),
       _random = random ?? Random(),
       _now = clock ?? DateTime.now {
    runId = _now().microsecondsSinceEpoch;
  }

  /// How many words there are to play. A course is no longer than this
  /// (unless the list is shorter than the shortest course), so no word
  /// comes up twice in a run except a missed word's second try.
  int get wordCount => _words.length;

  /// Tells this run apart from every other (for [WordStats.streak]).
  late final int runId;

  final List<SpellingWord> _words;
  final WordStatsStore _store;
  final Random _random;

  /// Tells the time. Tests can pass a pretend clock.
  final DateTime Function() _now;

  /// How many other words are played before a missed word comes back.
  final int retryAfter;

  /// The queue is put easiest first in groups of this many words (the
  /// shortest course a player can choose).
  static const int rampSize = 5;

  /// The most trouble words (missed the last time they were played) in
  /// each group of [rampSize].
  static const int troublePerGroup = 2;

  /// The most words to practise (trouble and halfway words together) in
  /// each group of [rampSize]: the rest are new words.
  static const int reviewPerGroup = 3;

  /// Missed the last time it was played (in an earlier run: a word put
  /// right later in the same run isn't trouble any more).
  bool _isTrouble(SpellingWord w) {
    final s = _stats[w.word];
    return s != null && s.timesWrong > 0 && s.streak == 0;
  }

  /// Right once in an earlier run, one more run to master it. (Right
  /// earlier in this run doesn't count: a second right answer in the same
  /// run wouldn't master it.)
  bool _isHalfway(SpellingWord w) {
    final s = _stats[w.word];
    return s != null && s.halfway && s.streakRun != runId;
  }

  // ── Choosing words ──────────────────────────────────────────────

  /// Words still to come, in order (the next one is at the front).
  final List<SpellingWord> _queue = [];

  /// Missed words waiting to come back, with the number [_served] must
  /// reach before each one is due.
  final List<({SpellingWord word, int dueAt})> _retries = [];

  /// How many words have been handed out this run.
  int _served = 0;

  SpellingWord? _last;

  /// The next word to play.
  SpellingWord next() {
    final word = _dueRetry() ?? _fromQueue();
    _served++;
    _last = word;
    return word;
  }

  /// A missed word that's due to come back, if there is one.
  SpellingWord? _dueRetry() {
    for (final r in _retries) {
      // Due, and not the word we just had.
      if (r.dueAt <= _served && r.word != _last) {
        _retries.remove(r);
        return r.word;
      }
    }
    return null;
  }

  /// The next word from the easiest-first queue.
  SpellingWord _fromQueue() {
    for (var tries = 0; tries < 2; tries++) {
      if (_queue.isEmpty) _refillQueue();
      // Skip words that are already waiting to come back as a retry, and
      // the word we just had (if there's any other choice).
      final i = _queue.indexWhere(
        (w) => w != _last && !_retries.any((r) => r.word == w),
      );
      if (i >= 0) return _queue.removeAt(i);
      _queue.clear(); // Nothing usable left: refill and try again.
    }
    // Only possible with a single word in the whole list.
    return _words.first;
  }

  /// Fills the queue with every word.
  ///
  /// Least recently played first (never played before all of them), ties
  /// in random order, then each group of [rampSize] put easiest first.
  ///
  /// If this isn't the first fill (the course is longer than the word
  /// list), words missed this run go first, most-missed first, so the
  /// player practices the ones they found hard.
  void _refillQueue() {
    final missed = _missedThisRun();
    _queue.addAll(missed);

    final never = DateTime(0);
    final tieBreak = {for (final w in _words) w: _random.nextDouble()};
    final rest =
        [
          for (final w in _words)
            if (!missed.contains(w)) w, // (Missed ones are already queued.)
        ]..sort((a, b) {
          // Words still to master come first.
          final masteredA = _stats[a.word]?.mastered ?? false;
          final masteredB = _stats[b.word]?.mastered ?? false;
          if (masteredA != masteredB) return masteredA ? 1 : -1;
          final lastA = _stats[a.word]?.lastSeen ?? never;
          final lastB = _stats[b.word]?.lastSeen ?? never;
          final byLastSeen = lastA.compareTo(lastB);
          if (byLastSeen != 0) return byLastSeen;
          return tieBreak[a]!.compareTo(tieBreak[b]!);
        });
    // Words to practise first, a few in each group: trouble words (the
    // ones waiting longest first), then halfway words (the ones played
    // longest ago first, as [rest] is). New words fill the rest of each
    // group, in order; once they run out, the words to practise do.
    final trouble = rest.where(_isTrouble).toList()
      ..sort((a, b) {
        final lastA = _stats[a.word]?.lastWrong ?? never;
        final lastB = _stats[b.word]?.lastWrong ?? never;
        return lastA.compareTo(lastB);
      });
    final halfway = rest.where(_isHalfway).toList();
    bool isMastered(SpellingWord w) => _stats[w.word]?.mastered ?? false;
    final others = rest
        .where((w) => !_isTrouble(w) && !_isHalfway(w) && !isMastered(w))
        .toList();
    // Mastered words last, after every word still to master.
    final mastered = rest.where(isMastered).toList();
    while (trouble.isNotEmpty ||
        halfway.isNotEmpty ||
        others.isNotEmpty ||
        mastered.isNotEmpty) {
      final group = <SpellingWord>[];
      while (group.length < troublePerGroup && trouble.isNotEmpty) {
        group.add(trouble.removeAt(0));
      }
      while (group.length < reviewPerGroup && halfway.isNotEmpty) {
        group.add(halfway.removeAt(0));
      }
      while (group.length < rampSize && others.isNotEmpty) {
        group.add(others.removeAt(0));
      }
      while (group.length < rampSize && trouble.isNotEmpty) {
        group.add(trouble.removeAt(0));
      }
      while (group.length < rampSize && halfway.isNotEmpty) {
        group.add(halfway.removeAt(0));
      }
      while (group.length < rampSize && mastered.isNotEmpty) {
        group.add(mastered.removeAt(0));
      }
      final order = {for (final (n, w) in group.indexed) w: n};
      group.sort((a, b) {
        final byDifficulty = a.game.difficulty.compareTo(b.game.difficulty);
        if (byDifficulty != 0) return byDifficulty;
        return order[a]!.compareTo(order[b]!);
      });
      _queue.addAll(group);
    }
  }

  /// A harder word for the bonus jump after a perfect run, from the same
  /// list: one not played this run if there is one (otherwise any but the
  /// last), the hardest first, then the most often missed, then one not
  /// mastered yet; ties in random order.
  SpellingWord bonusWord() {
    final played = {for (final a in _answers) a.word};
    final fresh = [
      for (final w in _words)
        if (!played.contains(w.word)) w,
    ];
    final others = [
      for (final w in _words)
        if (w != _last) w,
    ];
    final pool = fresh.isNotEmpty
        ? fresh
        : others.isNotEmpty
        ? others
        : _words;
    final tieBreak = {for (final w in pool) w: _random.nextDouble()};
    final ranked = [...pool]
      ..sort((a, b) {
        final byDifficulty = b.game.difficulty.compareTo(a.game.difficulty);
        if (byDifficulty != 0) return byDifficulty;
        final wrongA = _stats[a.word]?.timesWrong ?? 0;
        final wrongB = _stats[b.word]?.timesWrong ?? 0;
        if (wrongA != wrongB) return wrongB.compareTo(wrongA);
        final masteredA = _stats[a.word]?.mastered ?? false;
        final masteredB = _stats[b.word]?.mastered ?? false;
        if (masteredA != masteredB) return masteredA ? 1 : -1;
        return tieBreak[a]!.compareTo(tieBreak[b]!);
      });
    return ranked.first;
  }

  /// Words answered wrongly at least once this run, most mistakes first
  /// (shown on the results screen).
  List<SpellingWord> get missedThisRun => _missedThisRun();

  /// Words answered wrongly at least once this run, most mistakes first.
  /// (Words tied on mistakes keep the order they were first missed in.)
  List<SpellingWord> _missedThisRun() {
    final mistakes = <String, int>{};
    for (final a in _answers) {
      if (!a.correct) mistakes[a.word] = (mistakes[a.word] ?? 0) + 1;
    }
    // A map remembers the order its keys were added: first missed first.
    final firstMissed = mistakes.keys.toList();
    final names = [...firstMissed]
      ..sort((a, b) {
        final byCount = mistakes[b]!.compareTo(mistakes[a]!);
        if (byCount != 0) return byCount;
        return firstMissed.indexOf(a).compareTo(firstMissed.indexOf(b));
      });
    return [for (final n in names) _words.firstWhere((w) => w.word == n)];
  }

  // ── Recording answers ───────────────────────────────────────────

  final List<AnswerRecord> _answers = [];

  /// Every answer given this run, oldest first.
  List<AnswerRecord> get answers => List.unmodifiable(_answers);

  DateTime? _shownAt;

  /// The gapped word has just appeared: start timing the answer.
  void wordShown() => _shownAt = _now();

  /// The player answered [word] by picking [chosen] (null = no jump).
  /// Records the answer, updates the word's stats and saves them.
  ///
  /// Returns the record (handy for tests). The saving happens in the
  /// background (and only after [load]); await [saved] if you need to
  /// know it's finished.
  AnswerRecord recordAnswer(SpellingWord word, String? chosen) {
    final now = _now();
    final correct = chosen != null && word.game.isCorrect(chosen);
    final record = AnswerRecord(
      word: word.word,
      correct: correct,
      chosen: chosen,
      timeTaken: _shownAt == null ? Duration.zero : now.difference(_shownAt!),
      answeredAt: now,
    );
    if (correct && _answers.any((a) => a.word == word.word && !a.correct)) {
      _comebacks++;
    }
    _answers.add(record);
    _shownAt = null;

    // Missed it? Bring it back a few words from now.
    if (!correct) {
      _retries.add((word: word, dueAt: _served + retryAfter));
    }

    // Update the word's long-term stats.
    final stats = _stats.putIfAbsent(
      word.word,
      () => WordStats(word: word.word),
    );
    final wasMastered = stats.mastered;
    stats.timesSeen++;
    stats.lastSeen = now;
    if (!correct) {
      stats.timesWrong++;
      stats.lastWrong = now;
      stats.streak = 0;
      stats.streakRun = null;
    } else if (stats.streakRun != runId) {
      stats.streak++;
      stats.streakRun = runId;
      if (stats.mastered) stats._everMastered = true;
    }
    if (!wasMastered && stats.mastered) _newlyMastered.add(word.word);
    // Save, unless the old stats haven't been loaded yet: saving now would
    // overwrite them. (load() saves once it has merged everything.)
    if (_loaded) saved = _store.save(_stats);
    return record;
  }

  // ── Long-term stats ─────────────────────────────────────────────

  Map<String, WordStats> _stats = {};
  bool _loaded = false;

  /// Finishes when the latest save is done.
  Future<void> saved = Future.value();

  /// Loads the saved stats from the device. Call once at the start:
  /// nothing is saved until this has finished. (Words can be played
  /// before it finishes; their answers are merged in, then saved.)
  Future<void> load() async {
    final loaded = await _store.load();
    // Keep anything recorded while loading, on top of what was saved.
    for (final s in _stats.values) {
      final old = loaded[s.word];
      if (old != null) {
        // Answered right this run with no mistake yet: carry on the old
        // streak. (Checked before the old mistakes are added in.)
        if (s.timesWrong == 0 && s.streak > 0 && old.streakRun != runId) {
          s.streak += old.streak;
        }
        s.timesSeen += old.timesSeen;
        s.timesWrong += old.timesWrong;
        s.lastSeen ??= old.lastSeen;
        s.lastWrong ??= old.lastWrong;
      }
    }
    final recordedWhileLoading = _stats.isNotEmpty;
    _stats = {...loaded, ..._stats};
    _loaded = true;
    // If the first words were queued before the history arrived, queue
    // them again using it (when no word has been handed out yet).
    if (_served == 0) _queue.clear();
    if (recordedWhileLoading) saved = _store.save(_stats);
  }

  final List<String> _newlyMastered = [];

  int _comebacks = 0;

  /// Words got right this run after being missed earlier in it.
  int get comebacks => _comebacks;

  /// Words mastered this run (and still mastered), in the order they
  /// were mastered.
  List<String> get newlyMastered => [
    for (final w in _newlyMastered)
      if (_stats[w]?.mastered ?? false) w,
  ];

  /// Every word's saved history (read only).
  Map<String, WordStats> get allStats => Map.unmodifiable(_stats);

  /// The saved history for [word], or null if it's never been answered.
  WordStats? statsFor(String word) => _stats[word];

  /// Words the player finds hard: ever answered wrongly, most mistakes
  /// first (and most recently missed first when tied).
  List<WordStats> troubleWords({int? limit}) {
    final list = _stats.values.where((s) => s.timesWrong > 0).toList()
      ..sort((a, b) {
        final byWrong = b.timesWrong.compareTo(a.timesWrong);
        if (byWrong != 0) return byWrong;
        return (b.lastWrong ?? DateTime(0)).compareTo(
          a.lastWrong ?? DateTime(0),
        );
      });
    return limit == null ? list : list.take(limit).toList();
  }
}
