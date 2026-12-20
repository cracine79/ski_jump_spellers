import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/word_manager.dart';
import 'package:ski_jump_spellers/logic/puzzle_maker.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/logic/word_lists.dart';
import 'package:ski_jump_spellers/models/word_list.dart';
import 'package:ski_jump_spellers/screens/word_picker_screen.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';
import 'package:ski_jump_spellers/screens/trophies_screen.dart';
import 'package:ski_jump_spellers/logic/badges.dart';
import 'package:ski_jump_spellers/logic/high_scores.dart';
import 'package:ski_jump_spellers/screens/widgets/my_words.dart';
import 'package:ski_jump_spellers/screens/widgets/results_panel.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/screens/word_lists_screen.dart';

import 'fakes.dart';

const _maker = RulePuzzleMaker();

/// A list of [words] (each with its best puzzle).
WordList _list(
  List<String> words, {
  String id = 'test',
  String name = 'Week 12',
  DateTime? testDate,
  String sentence = '',
}) => WordList(
  id: id,
  name: name,
  testDate: testDate,
  words: [
    for (final w in words)
      ListWord(word: w, game: _maker.puzzlesFor(w).first, sentence: sentence),
  ],
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await WordLists.load();
  });

  group('the puzzle maker', () {
    test('makes valid puzzles for every built-in word and more', () {
      final words = [
        ...sampleWords.map((w) => w.word),
        'because',
        'friend',
        'said',
        'table',
        'smile',
        'light',
        'happy',
        'school',
        'phone',
        'nation',
        'bridge',
        'jumped',
        'rabbit',
        'quiet',
        'enough',
        'people',
        'could',
        'was',
        'the',
        'of',
        'Monday',
        'zz',
      ];
      for (final w in words) {
        final puzzles = _maker.puzzlesFor(w);
        expect(puzzles, isNotEmpty, reason: w);
        for (final p in puzzles) {
          expect(p.problems(w), isEmpty, reason: '$w: ${p.display}');
        }
      }
    });

    test('hides the tricky part first', () {
      String best(String w) {
        final p = _maker.puzzlesFor(w).first;
        return '${p.display} ${p.options.join('/')}';
      }

      expect(best('knife'), '_ife kn/n/gn');
      expect(best('write'), '_ite wr/r/rw');
      expect(best('light'), 'l_t igh/ie/y');
      expect(best('nation'), 'na_ tion/sion/shun');
      expect(best('bike'), 'b_ ike/yke/ik');
      expect(best('table'), 'tab_ le/el/al');
      expect(best('jump'), 'j_mp u/o/a');
      // A name keeps its capital in every choice.
      expect(best('Thursday'), 'Thursd_ ay/ai/a');
      expect(best('Uncle').startsWith('Unc_'), isTrue);
    });

    test('offers other letters to hide', () {
      final displays = _maker.puzzlesFor('rabbit').map((p) => p.display);
      expect(displays, containsAll(['ra_it', 'r_bbit', 'rabb_t']));
    });

    test('says what is wrong with a word it cannot use', () {
      expect(RulePuzzleMaker.problemWith('cat'), isNull);
      expect(RulePuzzleMaker.problemWith('a'), contains('2 letters'));
      expect(RulePuzzleMaker.problemWith('ice cream'), contains('letters'));
      expect(RulePuzzleMaker.problemWith('don\'t'), contains('letters'));
      expect(RulePuzzleMaker.problemWith('x' * 21), contains('20'));
      expect(_maker.puzzlesFor('a'), isEmpty);
    });
  });

  group('mastering a word', () {
    test(
      'right in two runs in a row masters it; a mistake starts again',
      () async {
        final store = MemoryWordStatsStore();
        var now = DateTime(2026, 12, 1);
        Future<WordManager> run() async {
          now = now.add(const Duration(hours: 1));
          final manager = WordManager(
            sampleWords,
            store: store,
            clock: () => now = now.add(const Duration(seconds: 1)),
          );
          await manager.load();
          return manager;
        }

        final word = sampleWords.first;
        final right = word.game.missing;
        final wrong = word.game.options.firstWhere((o) => o != right);

        // Run 1: right twice. Only counts once.
        final first = await run();
        first.recordAnswer(word, right);
        first.recordAnswer(word, right);
        await first.saved;
        expect(first.statsFor(word.word)!.streak, 1);
        expect(first.statsFor(word.word)!.mastered, isFalse);

        // Run 2: right again. Mastered.
        final second = await run();
        second.recordAnswer(word, right);
        await second.saved;
        expect(second.statsFor(word.word)!.mastered, isTrue);

        // Run 3: a mistake: not mastered any more. Then right in the same
        // run: 1 again.
        final third = await run();
        third.recordAnswer(word, wrong);
        expect(third.statsFor(word.word)!.mastered, isFalse);
        third.recordAnswer(word, right);
        expect(third.statsFor(word.word)!.streak, 1);
        await third.saved;
      },
    );

    test('words still to master come before mastered ones', () async {
      final store = MemoryWordStatsStore();
      final words = sampleWords.take(6).toList();
      store.saved = {
        for (final w in words.take(5))
          w.word: WordStats(
            word: w.word,
            timesSeen: 2,
            streak: 2,
            lastSeen: DateTime(2020),
          ),
      };
      final manager = WordManager(words, store: store);
      await manager.load();
      // The one not mastered comes first, though it was played later.
      expect(manager.next(), words[5]);
    });
  });

  group('list progress', () {
    final today = DateTime(2026, 12, 14); // A Monday.
    final stats = {
      'jump': WordStats(word: 'jump', streak: 2),
      'sled': WordStats(word: 'sled', streak: 1),
    };

    test('counts mastered words', () {
      final p = ListProgress(_list(['jump', 'sled', 'nest']), stats);
      expect(p.mastered, 1);
      expect(p.toGo, 2);
      expect(p.masteredText, '1 of 3 words mastered');
    });

    test('counts down to the test', () {
      String? test(int days) => ListProgress(
        _list(['jump'], testDate: today.add(Duration(days: days))),
        stats,
        today: today,
      ).testText;
      String? countdown(int days) => ListProgress(
        _list(['jump'], testDate: today.add(Duration(days: days))),
        stats,
        today: today,
      ).countdownText;

      expect(test(0), 'Test today!');
      expect(test(1), 'Test tomorrow');
      expect(test(4), 'Test Friday');
      expect(countdown(4), '4 days to go');
      expect(test(10), 'Test on Dec 24');
      expect(test(-1), isNull); // It has passed.
      expect(countdown(1), isNull);
      expect(
        ListProgress(_list(['jump']), stats, today: today).testText,
        isNull,
      );
    });
  });

  group('saved lists', () {
    test('are saved, played, and deleted', () async {
      final list = _list(
        ['knife', 'write', 'light'],
        testDate: DateTime(2026, 12, 18),
        sentence: 'Hello.',
      );
      await WordLists.save(list);
      await WordLists.setActive(list.id);

      // As if the app was opened again.
      WordLists.lists.value = const [];
      await WordLists.load();
      expect(WordLists.active!.name, 'Week 12');
      expect(WordLists.active!.testDate, DateTime(2026, 12, 18));
      expect(WordLists.activeWords.map((w) => w.word), [
        'knife',
        'write',
        'light',
      ]);
      expect(WordLists.activeWords.first.game.display, '_ife');
      expect(WordLists.activeWords.first.sentence, 'Hello.');

      await WordLists.delete(list.id);
      expect(WordLists.lists.value, isEmpty);
      expect(WordLists.active, isNull);
      expect(WordLists.activeWords, sampleWords); // Back to the built-in.
    });
  });

  test(
    'a word with no sentence is said twice: in the line, then alone',
    () async {
      final speaker = FakeSpeaker();
      final flow = WordFlow(
        speaker: speaker,
        sounds: FakeSounds(),
        words: _list(['knife', 'write', 'light']).spellingWords,
        bannerLead: Duration.zero,
        pauseBeforeSentence: Duration.zero,
      );
      await flow.startJump();
      final word = flow.word!.word;
      expect(speaker.spoken.first, contains(word)); // The hype line.
      expect(speaker.spoken.last, word); // Then on its own.
      expect(flow.phase, JumpPhase.showingWord);

      // Replay says it once (there's no sentence to follow).
      final before = speaker.spoken.length;
      await flow.replay();
      expect(speaker.spoken.sublist(before), [word]);
      flow.dispose();
    },
  );

  group('the screens', () {
    testWidgets('a sum keeps children out of the lists', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: WordPickerScreen(statsStore: MemoryWordStatsStore())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('My own lists'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No lists yet'), findsOneWidget);
      await tester.tap(find.text('Grown-ups: add or change lists'));
      await tester.pumpAndSettle();
      expect(find.text('Grown-ups only'), findsOneWidget);

      // Wrong: a new sum, still locked.
      await tester.enterText(find.byKey(const Key('parentGateAnswer')), '1');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Not quite. Try this one.'), findsOneWidget);

      // Right: in.
      final sum = RegExp(r'(\d) × (\d)').firstMatch(
        tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .firstWhere((t) => t.contains('×')),
      )!;
      final answer = int.parse(sum.group(1)!) * int.parse(sum.group(2)!);
      await tester.enterText(
        find.byKey(const Key('parentGateAnswer')),
        '$answer',
      );
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('SPELLING LISTS'), findsWidgets);
    });

    testWidgets('a grown-up types a list, checks it, and it is played', (
      tester,
    ) async {
      // A tall screen, so every word's card is in view.
      tester.view.physicalSize = const Size(402 * 3, 1800 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: WordListsScreen(statsStore: MemoryWordStatsStore())),
      );
      expect(find.text('Built-in words'), findsNothing);
      await tester.tap(find.text('New list'));
      await tester.pumpAndSettle();

      // Not ready: no name, no words.
      await tester.tap(find.byKey(const Key('saveList')));
      await tester.pump();
      expect(find.text('Give the list a name.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('listName')), 'Week 12');
      await tester.enterText(
        find.byKey(const Key('listWords')),
        'knife, write\nlight light',
      );
      await tester.pump();
      // Each word once, with its jump shown.
      expect(find.text('Save list (3 words)'), findsOneWidget);
      expect(find.text('kn'), findsOneWidget);
      expect(find.text('igh'), findsOneWidget);

      // Other letters for "light".
      await tester.tap(find.text('Other letters').last);
      await tester.pump();
      expect(find.text('igh'), findsNothing);

      await tester.tap(find.byKey(const Key('saveList')));
      await tester.pumpAndSettle();
      // Back on the lists, playing the new one.
      expect(find.text('"Week 12" is ready to play!'), findsOneWidget);
      expect(find.text('Playing this list'), findsOneWidget);
      expect(WordLists.active!.words.map((w) => w.word), [
        'knife',
        'write',
        'light',
      ]);
      expect(WordLists.active!.words.last.game.missing, isNot('igh'));
    });

    testWidgets('a bad word is pointed out', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: EditListScreen()));
      await tester.enterText(find.byKey(const Key('listName')), 'Week 1');
      await tester.enterText(find.byKey(const Key('listWords')), 'cat dog a');
      await tester.pump();
      await tester.tap(find.byKey(const Key('saveList')));
      await tester.pump();
      expect(find.text('Check this word: a'), findsOneWidget);
      expect(WordLists.lists.value, isEmpty);
    });

    testWidgets('My Words: a Trophies tab, only with a list', (tester) async {
      tester.view.physicalSize = const Size(402 * 3, 874 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      // The built-in words: Trophies opens on Badges, with no My Words.
      await tester.pumpWidget(
        MaterialApp(
          home: TrophiesScreen(
            badgeStore: MemoryBadgeStore(),
            highScoreStore: MemoryHighScoreStore(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('My Words'), findsNothing);
      expect(find.byType(MountainClimb), findsNothing);

      final list = _list([
        'knife',
        'write',
        'light',
      ], testDate: DateTime.now().add(const Duration(days: 3)));
      await WordLists.save(list);
      await WordLists.setActive(list.id);

      // With a list, it opens on My Words.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: TrophiesScreen(
            badgeStore: MemoryBadgeStore(),
            highScoreStore: MemoryHighScoreStore(),
            statsStore: MemoryWordStatsStore(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('My Words'), findsOneWidget);
      expect(find.text('WEEK 12'), findsWidgets);
      expect(find.text('3 sleeps until test day!'), findsOneWidget);
      expect(find.byType(MountainClimb), findsOneWidget);
      for (final w in ['knife', 'write', 'light']) {
        expect(find.text(w), findsOneWidget);
      }
      expect(find.text('0 of 3 words mastered'), findsWidgets);
      expect(find.text('PRACTICE!'), findsWidgets);

      // Switching to Badges and back.
      await tester.tap(find.bySemanticsLabel('Badges'));
      await tester.pumpAndSettle();
      expect(find.byType(MountainClimb), findsNothing);
      await tester.tap(find.bySemanticsLabel('My Words'));
      await tester.pumpAndSettle();
      expect(find.byType(MountainClimb), findsOneWidget);
    });

    testWidgets('the start screen has 4 buttons, with or without a list', (
      tester,
    ) async {
      final list = _list(['knife', 'write', 'light']);
      await WordLists.save(list);
      await WordLists.setActive(list.id);
      await tester.pumpWidget(
        const MaterialApp(home: StartScreen(animate: false)),
      );
      await tester.pump();
      expect(find.text('My Words'), findsNothing);
      for (final b in ['Characters', 'Settings', 'Trophies']) {
        expect(find.bySemanticsLabel(b), findsOneWidget);
      }
      expect(find.bySemanticsLabel(RegExp('^Shop')), findsOneWidget);
    });

    testWidgets('the results show words mastered this run', (tester) async {
      final list = _list(['knife', 'write', 'light']);
      final stats = RunStats(courseLength: 3);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ResultsPanel(
              stats: stats,
              listProgress: () => ListProgress(list, {
                'knife': WordStats(word: 'knife', streak: 2),
              }),
              newlyMastered: () => ['knife'],
              onPlayAgain: () {},
              onHome: () {},
            ),
          ),
        ),
      );
      stats.endRun();
      await tester.pumpAndSettle();
      expect(find.text('1 new word mastered!'), findsWidgets);
      expect(find.text('NEW'), findsOneWidget);
      expect(find.byType(MountainClimb), findsOneWidget);
      expect(find.text('Week 12: 1 of 3 words mastered'), findsOneWidget);
    });
  });

  test('the sleeps until test day, in words a child knows', () {
    ListProgress progress(int? days, {int mastered = 0}) => ListProgress(
      _list(
        ['jump', 'sled'],
        testDate: days == null
            ? null
            : DateTime(2026, 12, 14).add(Duration(days: days)),
      ),
      {
        for (final w in ['jump', 'sled'].take(mastered))
          w: WordStats(word: w, streak: 2),
      },
      today: DateTime(2026, 12, 14),
    );
    expect(sleepsText(progress(3)), '3 sleeps until test day!');
    expect(sleepsText(progress(1)), 'Test day tomorrow!');
    expect(sleepsText(progress(0)), "It's test day! You've got this!");
    expect(sleepsText(progress(-2)), isNull);
    expect(sleepsText(progress(null)), isNull);
    expect(
      sleepsText(progress(3, mastered: 2)),
      "You're ready! Every word mastered!",
    );
  });

  test('a run remembers the words it mastered', () async {
    final store = MemoryWordStatsStore()
      ..saved = {
        sampleWords[0].word: WordStats(
          word: sampleWords[0].word,
          streak: 1,
          streakRun: 1,
        ),
      };
    final manager = WordManager(sampleWords, store: store);
    await manager.load();
    manager.recordAnswer(sampleWords[0], sampleWords[0].game.missing);
    manager.recordAnswer(sampleWords[1], sampleWords[1].game.missing);
    expect(manager.newlyMastered, [sampleWords[0].word]);
    await manager.saved;
  });
}
