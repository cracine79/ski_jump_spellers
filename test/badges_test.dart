import 'package:ski_jump_spellers/logic/trick_log.dart';
import 'package:ski_jump_spellers/logic/play_log.dart';
import 'package:ski_jump_spellers/game/skier_moves.dart';
import 'package:ski_jump_spellers/data/word_categories.dart';
import 'package:ski_jump_spellers/data/characters.dart';

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/word_manager.dart';
import 'package:ski_jump_spellers/logic/badges.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/screens/start_layout.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';
import 'package:ski_jump_spellers/screens/trophies_screen.dart';
import 'package:ski_jump_spellers/screens/widgets/badge_medal.dart';
import 'package:ski_jump_spellers/screens/widgets/results_panel.dart';

GameBadge _badge(String id) => allBadges.firstWhere((b) => b.id == id);

Set<String> _wordsOf(int grade) => {
  for (final w in sampleWords)
    if (categoryFor(w.game.pattern)?.grade == grade) w.word,
};

void main() {
  group('the play history', () {
    test('counts days in a row, and a missed day starts over', () {
      final h = PlayHistory();
      void play(DateTime day, {String? category, bool homework = false}) =>
          h.addRun(
            categoryId: category,
            homework: homework,
            characterId: 'skier',
            finished: true,
            now: day,
          );
      play(DateTime(2026, 12, 30, 9), category: 'magic_e');
      play(DateTime(2026, 12, 30, 18), category: 'magic_e'); // Same day.
      play(DateTime(2026, 12, 31), homework: true);
      play(DateTime(2027, 1, 1)); // Across the new year.
      expect(h.dayStreak, 3);
      play(DateTime(2027, 1, 3)); // Missed a day.
      expect(h.dayStreak, 1);
      expect(h.bestDayStreak, 3);
      expect(h.categories, {'magic_e'});
      expect(h.homeworkRuns, 1);
    });

    test('only finished runs count for Team Player, and it is saved', () async {
      final log = MemoryPlayLog();
      final h = await log.load();
      for (final (id, done) in [('skier', true), ('ruby', false)]) {
        h.addRun(
          categoryId: null,
          homework: false,
          characterId: id,
          finished: done,
          now: DateTime(2026, 12, 20),
        );
      }
      await log.save(h);
      expect((await log.load()).finishedWith, {'skier'});
    });
  });

  group('the other new badges', () {
    test('levels go by the facts', () {
      expect(
        _badge('trail_explorer').levelFor(BadgeFacts(categoriesPlayed: 11)),
        2,
      );
      expect(
        _badge('big_word_boss').levelFor(BadgeFacts(longestWordRight: 9)),
        0,
      );
      expect(
        _badge('big_word_boss').levelFor(BadgeFacts(longestWordRight: 10)),
        1,
      );
      expect(
        _badge('never_give_up').levelFor(BadgeFacts(masteredAfterMisses: true)),
        1,
      );
      expect(_badge('homework_hero').levelFor(BadgeFacts(homeworkRuns: 30)), 3);
      expect(
        _badge('snow_day_streak').levelFor(BadgeFacts(bestDayStreak: 7)),
        2,
      );
      expect(
        _badge('world_traveler').levelFor(BadgeFacts(allThemesOwned: true)),
        1,
      );
      expect(
        _badge('team_player').levelFor(BadgeFacts(charactersFinishedWith: 4)),
        2,
      );
      expect(
        _badge('yeti_sighting').levelFor(BadgeFacts(characterId: 'yeti')),
        1,
      );
      expect(
        _badge('yeti_sighting').levelFor(BadgeFacts(characterId: 'penny')),
        0,
      );
    });

    test('Oopsie Daisy needs two wipeouts and the finish line', () {
      final oops = _badge('oopsie_daisy');
      expect(oops.levelFor(BadgeFacts(finished: true, wipeouts: 2)), 1);
      expect(oops.levelFor(BadgeFacts(finished: false, wipeouts: 3)), 0);
      expect(oops.levelFor(BadgeFacts(finished: true, wipeouts: 1)), 0);
    });

    test('secret badges stay hidden until earned', () {
      final yeti = _badge('yeti_sighting');
      expect(yeti.secret, isTrue);
      expect(yeti.shownName(0), '???');
      expect(yeti.shownIcon(0), Icons.question_mark_rounded);
      expect(yeti.shownHint(1, 0), isNot(contains('Yeti')));
      expect(yeti.shownName(1), 'Yeti Sighting');
      expect(_badge('big_word_boss').shownName(0), 'Big Word Boss');
    });
  });

  group('the Mountains', () {
    test('a patch for every category and a champ for every grade', () {
      for (final c in wordCategories) {
        final patch = _badge('category_${c.id}');
        expect(patch.name, c.name);
        final total = sampleWords
            .where((w) => c.patterns.contains(w.game.pattern))
            .length;
        expect(patch.goals, [5, 12, total]);
        expect(patch.hint(5), 'Master 5 ${c.name} words');
        expect(patch.hint(total), 'Master all $total ${c.name} words');
      }
      expect(_badge('mountain_1').name, 'Bunny Hill Champ');
      expect(_badge('mountain_4').name, 'Double Black Champ');
      expect(_badge('top_of_the_world').group, BadgeGroup.doubleBlack);
    });

    test('a patch: bronze, silver, then gold for every word mastered', () {
      final magicE = wordCategories.firstWhere((c) => c.id == 'magic_e');
      final words = {
        for (final w in sampleWords)
          if (magicE.patterns.contains(w.game.pattern)) w.word,
      };
      final patch = _badge('category_magic_e');
      final allButOne = words.skip(1).toSet();
      expect(
        patch.levelFor(BadgeFacts(masteredWords: words.take(4).toSet())),
        0,
      );
      expect(
        patch.levelFor(BadgeFacts(masteredWords: words.take(5).toSet())),
        1,
      );
      expect(
        patch.levelFor(BadgeFacts(masteredWords: words.take(12).toSet())),
        2,
      );
      expect(patch.levelFor(BadgeFacts(masteredWords: allButOne)), 2);
      expect(patch.levelFor(BadgeFacts(masteredWords: words)), 3);
      // Words from other categories don't count.
      expect(patch.levelFor(BadgeFacts(masteredWords: _wordsOf(2))), 0);
      // One category isn't the whole mountain.
      expect(
        _badge('mountain_1').levelFor(BadgeFacts(masteredWords: words)),
        0,
      );
    });

    test('a champ for a whole grade, and Top of the World for all four', () {
      final second = _wordsOf(2);
      expect(
        _badge('mountain_2').levelFor(BadgeFacts(masteredWords: second)),
        1,
      );
      expect(
        _badge('top_of_the_world').levelFor(BadgeFacts(masteredWords: second)),
        0,
      );
      final every = {for (var g = 1; g <= 4; g++) ..._wordsOf(g)};
      final f = BadgeFacts(masteredWords: every);
      for (var g = 1; g <= 4; g++) {
        expect(_badge('mountain_$g').levelFor(f), 1);
      }
      expect(_badge('top_of_the_world').levelFor(f), 1);
    });
  });

  group('the trick badges', () {
    SkiCharacter who(String id) => characters.firstWhere((c) => c.id == id);
    String own(SkiCharacter c, {bool superTrick = false}) => TrickBook.keyOf(
      c.tricks.firstWhere((t) => t.isSuper == superTrick).trick,
    );

    test('a run counts its tricks, every 360 as one, and its super tricks', () {
      final stats = RunStats(courseLength: 5)
        ..recordTrick(Trick.forStreak(1, Random(1)))
        ..recordTrick(const Trick('360 TAIL GRAB!', []))
        ..recordTrick(const Trick('360!', []))
        ..recordTrick(
          who('yeti').tricks
              .firstWhere((t) => t.name == 'DOUBLE BACKFLIP!')
              .trick,
        );
      expect(stats.tricksLanded, contains('360'));
      expect(stats.tricksLanded, contains('DOUBLE BACKFLIP'));
      expect(stats.tricksLanded.where((t) => t.startsWith('360')), ['360']);
      expect(stats.superTricks, 1);
    });

    test('bonus tricks count towards no trick badge', () {
      final maple = who('moose');
      final bonus = {
        for (final t in maple.tricks)
          if (t.isBonus) TrickBook.keyOf(t.trick),
      };
      expect(bonus, hasLength(2));
      expect(TrickBook.allFor(maple), isNot(contains(anyOf(bonus.toList()))));
      expect(TrickBook.withOwnTrick({'moose': bonus}, superTricks: true), 0);
      // Every other trick is enough for Trick Collector.
      expect(
        TrickBook.withEveryTrick({'moose': TrickBook.allFor(maple).toSet()}),
        1,
      );
    });

    test('tricks are remembered for each character, run after run', () async {
      final log = MemoryTrickLog();
      await TrickBook.add(log, 'penny', {'FLAP FLAP'});
      final tricks = await TrickBook.add(log, 'penny', {'TAIL GRAB'});
      expect(tricks['penny'], {'FLAP FLAP', 'TAIL GRAB'});
    });

    test(
      'Signature Move and Superstar: bronze, silver, gold by characters',
      () {
        final ids = ['skier', 'ruby', 'penny', 'benny', 'moose', 'yeti'];
        Map<String, Set<String>> landed(int n, {bool superTrick = false}) => {
          for (final id in ids.take(n))
            id: {own(who(id), superTrick: superTrick)},
        };
        expect(TrickBook.withOwnTrick(landed(1)), 1);
        expect(TrickBook.withOwnTrick(landed(1), superTricks: true), 0);
        expect(
          TrickBook.withOwnTrick(
            landed(3, superTrick: true),
            superTricks: true,
          ),
          3,
        );

        final signature = _badge('signature_move');
        expect(signature.levelFor(const BadgeFacts(signatureCharacters: 1)), 1);
        expect(signature.levelFor(const BadgeFacts(signatureCharacters: 3)), 2);
        expect(signature.levelFor(const BadgeFacts(signatureCharacters: 6)), 3);
        expect(
          _badge('superstar')
              .levelFor(const BadgeFacts(superstarCharacters: 6)),
          3,
        );
      },
    );

    test('Trick Collector: every trick one character can do', () {
      final zack = who('skier');
      final all = TrickBook.allFor(zack).toSet();
      expect(all, containsAll(['TAIL GRAB', '360', '720', 'SKY SPRINT']));
      expect(TrickBook.withEveryTrick({'skier': all}), 1);
      expect(
        TrickBook.withEveryTrick({
          'skier': all.difference({'SUPER ZACK'}),
        }),
        0,
      );
      // The Yeti's double backflip counts as one of his tricks.
      expect(TrickBook.allFor(who('yeti')), contains('DOUBLE BACKFLIP'));
      expect(
        _badge('trick_collector')
            .levelFor(const BadgeFacts(trickCollectorCharacters: 3)),
        2,
      );
    });

    test('Triple Super and Long Haul', () {
      expect(
        _badge('triple_super').levelFor(const BadgeFacts(superTricks: 2)),
        0,
      );
      expect(
        _badge('triple_super').levelFor(const BadgeFacts(superTricks: 3)),
        1,
      );
      final haul = _badge('long_haul');
      expect(
        haul.levelFor(const BadgeFacts(courseLength: 20)),
        0,
      ); // Didn't finish.
      expect(
        haul.levelFor(const BadgeFacts(finished: true, courseLength: 10)),
        1,
      );
      expect(
        haul.levelFor(const BadgeFacts(finished: true, courseLength: 20)),
        3,
      );
    });
  });

  test('every badge has its own id, and goals that go up', () {
    expect(allBadges.map((b) => b.id).toSet(), hasLength(allBadges.length));
    for (final b in allBadges) {
      expect(b.levels, anyOf(1, 3), reason: b.id);
      for (var i = 1; i < b.goals.length; i++) {
        expect(b.goals[i], greaterThan(b.goals[i - 1]), reason: b.id);
      }
    }
  });

  test('bronze, silver and gold come from the goals', () {
    final bigAir = _badge('big_air');
    expect(bigAir.levelFor(const BadgeFacts(longestJump: 49)), 0);
    expect(bigAir.levelFor(const BadgeFacts(longestJump: 50)), 1);
    expect(bigAir.levelFor(const BadgeFacts(longestJump: 95)), 2);
    expect(bigAir.levelFor(const BadgeFacts(longestJump: 130)), 3);
    expect(bigAir.nextHint(0), 'Jump 50 ft');
    expect(bigAir.nextHint(2), 'Jump 110 ft');
    expect(bigAir.nextHint(3), isNull);
    expect(bigAir.nameAt(2), 'Big Air (Silver)');

    final speedy = _badge('speedy');
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 39.9)), 0);
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 49.9)), 1);
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 61)), 2);
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 65)), 3);
    // At silver, a tip that longer runs go faster (and none once maxed).
    expect(speedy.tipAt(1), isNull);
    expect(speedy.tipAt(2), 'Longer runs go faster!');
    expect(speedy.tipAt(3), isNull);
  });

  test('a clean run and a perfect run need the finish line', () {
    final clean = _badge('clean_run');
    final perfect = _badge('perfect_speller');
    expect(clean.levelFor(const BadgeFacts(finished: true)), 1);
    expect(
      clean.levelFor(const BadgeFacts(finished: true, obstaclesHit: 1)),
      0,
    );
    expect(clean.levelFor(const BadgeFacts()), 0); // Out of lives.
    expect(
      perfect.levelFor(
        const BadgeFacts(finished: true, courseLength: 10, wordsRight: 10),
      ),
      1,
    );
    expect(
      perfect.levelFor(
        const BadgeFacts(finished: true, courseLength: 10, wordsRight: 9),
      ),
      0,
    );
  });

  test('badges are saved, only go up, and runs are counted', () async {
    final store = MemoryBadgeStore();
    var earned = await BadgeBook.award(
      store,
      (runs) => BadgeFacts(runsPlayed: runs, longestJump: 85, bestStreak: 5),
    );
    expect(earned.map((e) => '${e.badge.id} ${e.level}'), [
      'big_air 2',
      'hot_streak 1',
    ]);
    expect(await store.runsPlayed(), 1);

    // A worse run: nothing new, and nothing taken away.
    earned = await BadgeBook.award(
      store,
      (runs) => BadgeFacts(runsPlayed: runs, longestJump: 40),
    );
    expect(earned, isEmpty);
    expect((await store.levels())['big_air'], 2);

    // A better one moves it up to gold.
    earned = await BadgeBook.award(
      store,
      (runs) => BadgeFacts(runsPlayed: runs, longestJump: 120),
    );
    expect(earned.single.level, 3);
    expect(await store.runsPlayed(), 3);
  });

  test('the 10th run earns Ski Buddy', () async {
    final store = MemoryBadgeStore(null, 9);
    final earned = await BadgeBook.award(
      store,
      (runs) => BadgeFacts(runsPlayed: runs),
    );
    expect(earned.single.badge.id, 'ski_buddy');
  });

  test('obstacle hits are counted', () {
    final stats = RunStats()
      ..recordHit()
      ..recordHit();
    expect(stats.obstaclesHit, 2);
  });

  test('a comeback is a word got right after missing it this run', () {
    final manager = WordManager(sampleWords);
    final word = sampleWords.first;
    final wrong = word.game.options.firstWhere((o) => !word.game.isCorrect(o));
    manager.recordAnswer(word, word.game.missing);
    expect(manager.comebacks, 0); // Right first time isn't a comeback.
    manager.recordAnswer(word, wrong);
    manager.recordAnswer(word, word.game.missing);
    expect(manager.comebacks, 1);
  });

  testWidgets('new badges pop up on the results, then stay listed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final saved = ValueNotifier<SavedTotals?>(null);
    addTearDown(saved.dispose);
    final stats = RunStats(courseLength: 4);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ResultsPanel(
            stats: stats,
            saved: saved,
            onPlayAgain: () {},
            onHome: () {},
          ),
        ),
      ),
    );
    stats
      ..recordCorrect()
      ..endRun();
    await tester.pumpAndSettle();

    saved.value = SavedTotals(
      stars: 1,
      snowflakes: 30,
      badges: [
        (badge: _badge('big_air'), level: 1),
        (badge: _badge('clean_run'), level: 1),
      ],
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('NEW BADGES!'), findsWidgets);
    expect(find.text('Big Air (Bronze)'), findsWidgets);
    expect(find.text('Clean Run'), findsWidgets);

    await tester.tap(find.text('Yay!'));
    await tester.pump();
    expect(find.text('NEW BADGES!'), findsNothing);
    // Still listed on the results.
    expect(find.text('New badges!'), findsWidgets);
    expect(find.text('Big Air (Bronze)'), findsOneWidget);
  });

  testWidgets('the trophies screen shows every badge, earned or not', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TrophiesScreen(badgeStore: MemoryBadgeStore({'big_air': 2})),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / ${allBadges.length}'), findsWidgets);
    expect(find.text('Next: Jump 110 ft'), findsOneWidget);
    expect(find.text('Finish a run without hitting anything'), findsOneWidget);
    int levelOf(String id) => tester
        .widgetList<BadgeMedal>(find.byType(BadgeMedal))
        .firstWhere((m) => m.badge.id == id)
        .level;
    expect(levelOf('big_air'), 2);
    expect(levelOf('clean_run'), 0);

    // Tap a badge to see all its levels.
    await tester.ensureVisible(find.text('Big Air'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big Air'));
    await tester.pumpAndSettle();
    expect(find.text('Bronze: Jump 50 ft'), findsOneWidget);
    expect(find.text('Gold: Jump 110 ft'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Gold: Jump 110 ft'), findsNothing);

    // The last shelf is further down.
    await tester.scrollUntilVisible(find.text('Full Crew'), 200);
    expect(find.text('Unlock every character'), findsOneWidget);
  });

  testWidgets('the start screen has Trophies, and sound in the corner', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.pump();
    final sound = tester.getRect(find.bySemanticsLabel('Sound on'));
    expect(sound.top, lessThan(150)); // Up in the top corner.
    expect(sound.left, lessThan(60));

    await tester.tap(find.bySemanticsLabel('Trophies'));
    await tester.pumpAndSettle();
    expect(find.byType(TrophiesScreen), findsOneWidget);
  });

  test('All the Snowflakes: every one picked up, and the run finished', () {
    final all = _badge('all_the_snowflakes');
    expect(
      all.levelFor(const BadgeFacts(finished: true, snowflakesOffered: 30)),
      1,
    );
    expect(
      all.levelFor(
        const BadgeFacts(
          finished: true,
          snowflakesOffered: 30,
          snowflakesMissed: 1,
        ),
      ),
      0,
    );
    expect(all.levelFor(const BadgeFacts(snowflakesOffered: 30)), 0);
    // A run with no snowflakes at all doesn't count.
    expect(all.levelFor(const BadgeFacts(finished: true)), 0);
  });

  test('missed snowflakes are counted', () {
    final stats = RunStats()
      ..offerSnowflake()
      ..offerSnowflake()
      ..missSnowflake();
    expect(stats.snowflakesMissed, 1);
  });

  test('a new player starts on 5 words, and 5 words can earn 3 stars', () {
    expect(GameSettings.wordsPerCourse, 5);
    expect(GameSettings.threeStarMinWords, 5);
  });

  test('the start screen lays out on every phone and iPad size', () {
    for (final size in const [
      Size(375, 667),
      Size(393, 852),
      Size(440, 956), // Used to crash: a rounding error.
      Size(430, 932),
      Size(820, 1180),
      Size(1032, 1376),
    ]) {
      final layout = StartLayout(size, const EdgeInsets.only(top: 50));
      expect(layout.crestY, inInclusiveRange(0, size.height), reason: '$size');
    }
  });
}
