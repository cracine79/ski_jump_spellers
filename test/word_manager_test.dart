import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/word_manager.dart';
import 'package:ski_jump_spellers/models/spelling_word.dart';

SpellingWord _word(String name) =>
    sampleWords.firstWhere((w) => w.word == name);

String _wrongFor(SpellingWord w) =>
    w.game.options.firstWhere((o) => !w.game.isCorrect(o));

void main() {
  test('every word before any repeats, easiest first in each group', () {
    final manager = WordManager(sampleWords, random: Random(1));
    final firstRound = [for (final _ in sampleWords) manager.next()];

    expect(firstRound.toSet(), hasLength(sampleWords.length));
    for (var i = 0; i < firstRound.length; i += WordManager.rampSize) {
      final group = firstRound.skip(i).take(WordManager.rampSize);
      final levels = group.map((w) => w.game.difficulty).toList();
      expect(levels, List.of(levels)..sort());
    }
  });

  test('not just the easy words: harder ones come up in short courses', () {
    // Two first courses of 5, with different random orders.
    final seen = <SpellingWord>{};
    for (var seed = 0; seed < 10; seed++) {
      final manager = WordManager(sampleWords, random: Random(seed));
      seen.addAll([for (var i = 0; i < 5; i++) manager.next()]);
    }
    expect(seen.where((w) => w.game.difficulty > 1), isNotEmpty);
  });

  test('words not played for longest come first, never-played first', () async {
    final now = DateTime(2026, 12, 18);
    final store = MemoryWordStatsStore();
    // Every word played, an hour apart, in list order...
    for (final (i, w) in sampleWords.indexed) {
      store.saved[w.word] = WordStats(
        word: w.word,
        timesSeen: 1,
        lastSeen: now.subtract(Duration(hours: sampleWords.length - i)),
      );
    }
    // ...except one, never played.
    final fresh = sampleWords.last;
    store.saved.remove(fresh.word);
    final manager = WordManager(sampleWords, store: store, random: Random(4));
    await manager.load();
    final firstFive = [for (var i = 0; i < 5; i++) manager.next()];
    // The never-played word and the four played longest ago (the first
    // four in the list), easiest first.
    expect(firstFive.toSet(), {fresh, ...sampleWords.take(4)});
  });

  test('never the same word twice in a row', () {
    final manager = WordManager(sampleWords, random: Random(2));
    var last = manager.next();
    for (var i = 0; i < 300; i++) {
      final next = manager.next();
      expect(next, isNot(same(last)));
      if (i % 4 == 0) manager.recordAnswer(next, null); // Some misses.
      last = next;
    }
  });

  test('a missed word comes back a few words later', () {
    final manager = WordManager(sampleWords, retryAfter: 3);
    final missed = manager.next();
    manager.recordAnswer(missed, _wrongFor(missed));

    final upcoming = [for (var i = 0; i < 4; i++) manager.next()];
    expect(upcoming.take(2), isNot(contains(missed))); // Not straight away.
    expect(upcoming, contains(missed)); // But soon.
    expect(upcoming.where((w) => w == missed), hasLength(1));
  });

  test('a word got right does not come back early', () {
    final manager = WordManager(sampleWords, random: Random(3));
    final first = manager.next();
    manager.recordAnswer(first, first.game.missing);
    final rest = [for (var i = 1; i < sampleWords.length; i++) manager.next()];
    expect(rest, isNot(contains(first)));
  });

  test('every answer is recorded: word, right or wrong, choice, time', () {
    var now = DateTime(2026, 12, 17, 10);
    final manager = WordManager(sampleWords, clock: () => now);
    final knife = _word('knife');

    manager.wordShown();
    now = now.add(const Duration(seconds: 4));
    manager.recordAnswer(knife, 'gn');
    manager.wordShown();
    now = now.add(const Duration(seconds: 2));
    manager.recordAnswer(knife, 'kn');
    manager.recordAnswer(knife, null); // Skied past every jump.

    final a = manager.answers;
    expect(a, hasLength(3));
    expect((a[0].word, a[0].correct, a[0].chosen), ('knife', false, 'gn'));
    expect(a[0].timeTaken, const Duration(seconds: 4));
    expect((a[1].correct, a[1].chosen), (true, 'kn'));
    expect(a[1].timeTaken, const Duration(seconds: 2));
    expect((a[2].correct, a[2].chosen), (false, null));
  });

  test('per-word stats are saved and loaded back next time', () async {
    final store = MemoryWordStatsStore();
    var now = DateTime(2026, 12, 17, 10);
    final first = WordManager(sampleWords, store: store, clock: () => now);
    await first.load();
    final lamb = _word('lamb');
    first.recordAnswer(lamb, _wrongFor(lamb));
    now = now.add(const Duration(minutes: 1));
    first.recordAnswer(lamb, lamb.game.missing);
    await first.saved;

    // A new run, later: the history is still there.
    final second = WordManager(sampleWords, store: store);
    await second.load();
    final stats = second.statsFor('lamb')!;
    expect(stats.timesSeen, 2);
    expect(stats.timesWrong, 1);
    expect(stats.timesRight, 1);
    expect(stats.lastSeen, DateTime(2026, 12, 17, 10, 1));
    expect(stats.lastWrong, DateTime(2026, 12, 17, 10));
  });

  test('answers given before loading finishes are kept', () async {
    final store = MemoryWordStatsStore()
      ..saved = {'lamb': WordStats(word: 'lamb', timesSeen: 5, timesWrong: 2)};
    final manager = WordManager(sampleWords, store: store);
    final lamb = _word('lamb');
    manager.recordAnswer(lamb, _wrongFor(lamb)); // Before load().
    await manager.load();
    expect(manager.statsFor('lamb')!.timesSeen, 6);
    expect(manager.statsFor('lamb')!.timesWrong, 3);
  });

  test('trouble words: most mistakes first', () {
    final manager = WordManager(sampleWords);
    for (final (name, misses) in [('lamb', 1), ('castle', 3), ('knife', 2)]) {
      final w = _word(name);
      for (var i = 0; i < misses; i++) {
        manager.recordAnswer(w, _wrongFor(w));
      }
    }
    manager.recordAnswer(_word('boat'), _word('boat').game.missing);

    expect(manager.troubleWords().map((s) => s.word), [
      'castle',
      'knife',
      'lamb',
    ]);
    expect(manager.troubleWords(limit: 1).single.word, 'castle');
  });

  test('the device store saves and loads through shared_preferences', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DeviceWordStatsStore();
    expect(await store.load(), isEmpty);

    await store.save({
      'whale': WordStats(
        word: 'whale',
        timesSeen: 3,
        timesWrong: 1,
        lastSeen: DateTime(2026, 12, 1),
      ),
    });
    final loaded = await store.load();
    expect(loaded['whale']!.timesSeen, 3);
    expect(loaded['whale']!.lastSeen, DateTime(2026, 12, 1));
    expect(loaded['whale']!.lastWrong, isNull);
  });

  test('damaged saved data starts fresh instead of crashing', () async {
    SharedPreferences.setMockInitialValues({
      DeviceWordStatsStore.key: 'not json at all',
    });
    expect(await DeviceWordStatsStore().load(), isEmpty);
  });

  test('a course longer than the list: missed words first, then easiest', () {
    // Two easy words and one hard one, so the list runs out quickly.
    final easy = sampleWords.where((w) => w.game.difficulty == 1).take(2);
    final hard = sampleWords.firstWhere((w) => w.game.difficulty == 3);
    final manager = WordManager([...easy, hard], retryAfter: 1);

    // First time through, with one easy word missed (and then got right
    // when it came back as a retry).
    final first = manager.next();
    manager.recordAnswer(first, _wrongFor(first));
    final second = manager.next();
    manager.recordAnswer(second, second.game.missing);
    expect(manager.next(), same(first)); // The retry.
    manager.recordAnswer(first, first.game.missing);
    expect(manager.next(), same(hard));
    manager.recordAnswer(hard, hard.game.missing);

    // The list has run out: the missed word first, then the easiest.
    expect(manager.next(), same(first));
    expect(manager.next(), same(second));
    expect(manager.next(), same(hard));
  });

  test('words missed last time come back first, a few per group', () async {
    final now = DateTime(2026, 12, 18);
    final store = MemoryWordStatsStore();
    // Five words missed in an earlier run (and never put right)...
    final missed = sampleWords.skip(20).take(5).toList();
    for (final (i, w) in missed.indexed) {
      store.saved[w.word] = WordStats(
        word: w.word,
        timesSeen: 1,
        timesWrong: 1,
        lastSeen: now.subtract(Duration(hours: 5 - i)),
        lastWrong: now.subtract(Duration(hours: 5 - i)),
      );
    }
    // ...and one missed, then got right in a later run: not trouble now.
    final fixed = sampleWords[40];
    store.saved[fixed.word] = WordStats(
      word: fixed.word,
      timesSeen: 2,
      timesWrong: 1,
      streak: 1,
      lastSeen: now,
      lastWrong: now.subtract(const Duration(days: 1)),
    );
    final manager = WordManager(sampleWords, store: store, random: Random(2));
    await manager.load();
    final first15 = [for (var i = 0; i < 15; i++) manager.next()];
    // Two in each group of five, the longest-waiting first.
    for (var g = 0; g < 3; g++) {
      final group = first15.skip(g * 5).take(5).toSet();
      final expected = missed.skip(g * 2).take(2).toSet();
      expect(group.intersection(missed.toSet()), expected, reason: 'group $g');
    }
    expect(first15, isNot(contains(fixed)));
  });

  test('the bonus word: a hard one not played this run, from the list', () {
    final manager = WordManager(sampleWords, random: Random(3));
    final played = <String>{};
    for (var i = 0; i < 5; i++) {
      final w = manager.next();
      manager.recordAnswer(w, w.game.missing);
      played.add(w.word);
    }
    final bonus = manager.bonusWord();
    expect(sampleWords, contains(bonus));
    expect(played, isNot(contains(bonus.word)));
    final hardestLeft = sampleWords
        .where((w) => !played.contains(w.word))
        .map((w) => w.game.difficulty)
        .reduce(max);
    expect(bonus.game.difficulty, hardestLeft);
  });

  test('the bonus word from a list that has all been played', () {
    final two = [_word(sampleWords[0].word), _word(sampleWords[1].word)];
    final manager = WordManager(two, random: Random(1));
    for (var i = 0; i < 2; i++) {
      final w = manager.next();
      manager.recordAnswer(w, w.game.missing);
    }
    final last = manager.answers.last.word;
    expect(manager.bonusWord().word, isNot(last)); // Not the one just had.
    final one = WordManager([two.first]);
    one.recordAnswer(one.next(), two.first.game.missing);
    expect(one.bonusWord(), two.first); // The only word there is.
  });
}
