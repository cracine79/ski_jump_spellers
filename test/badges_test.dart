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

void main() {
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
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 44.9)), 1);
    expect(speedy.levelFor(const BadgeFacts(topSpeed: 61)), 3);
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
