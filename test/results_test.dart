import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/data/characters.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/skier_sheet.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/logic/run_rating.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/screens/characters_screen.dart';
import 'package:ski_jump_spellers/logic/star_bank.dart';
import 'package:ski_jump_spellers/screens/widgets/results_panel.dart';

void main() {
  /// A finished run of [words] words: [wrong] of them wrong (at the end),
  /// and [kept] of [offered] slope snowflakes picked up and kept.
  RunStats run({
    int words = 8,
    int wrong = 0,
    int offered = 40,
    int kept = 40,
    bool finish = true,
  }) {
    final s = RunStats(courseLength: words);
    for (var i = 0; i < offered; i++) {
      s.offerSnowflake();
    }
    s.earnSnowflakes(kept);
    for (var i = 0; i < words - wrong; i++) {
      s.recordCorrect();
      s.earnSnowflakes(s.jumpBonus, jumpBonus: true);
    }
    for (var i = 0; i < wrong; i++) {
      s.recordWipeout();
    }
    if (finish) s.endRun();
    return s;
  }

  group('stars', () {
    test('none without reaching the finish line', () {
      final s = RunStats(courseLength: 8)
        ..recordWipeout()
        ..recordWipeout()
        ..recordWipeout()
        ..endRun();
      expect(s.finishedCourse, isFalse);
      expect(RunRating.starsFor(s), 0);
    });

    test('three only for perfect spelling and most of the snowflakes', () {
      expect(RunRating.starsFor(run()), 3);
      expect(RunRating.starsFor(run(kept: 20)), 3); // Half of them.
      expect(RunRating.starsFor(run(kept: 16)), 3); // 40% of them.
      expect(RunRating.starsFor(run(kept: 12)), 2); // 30% of them.
      expect(RunRating.starsFor(run(wrong: 1)), 2); // One wrong.
    });

    test('three needs a course of 5 words or more', () {
      expect(RunRating.starsFor(run(words: 4)), 2);
      expect(RunRating.starsFor(run(words: 5)), 3);
    });

    test('wrong answers and lost snowflakes bring it down to one', () {
      // Two wrong, breaking the streak twice.
      final s = RunStats(courseLength: 8);
      for (var i = 0; i < 40; i++) {
        s
          ..offerSnowflake()
          ..earnSnowflakes(1);
      }
      for (final right in [true, true, false, true, true, false, true, true]) {
        right ? s.recordCorrect() : s.recordWipeout();
      }
      s.endRun();
      expect(RunRating.starsFor(s), 1);
      expect(RunRating.starsFor(run(wrong: 1, kept: 10)), 2);
      expect(RunRating.starsFor(run(wrong: 2, kept: 4)), 1);
    });

    test('jump bonuses don\'t count as slope snowflakes', () {
      final s = run(kept: 0);
      expect(s.snowflakesEarned, greaterThan(0));
      expect(RunRating.snowflakeShare(s), 0);
      expect(RunRating.pointsShare(s), 1);
    });
  });

  test('characters unlock as stars add up', () {
    // Zack and Ruby are free from the start.
    expect(characters.where((c) => c.starsNeeded == 0).map((c) => c.name), [
      'Zack',
      'Ruby',
    ]);
    final penny = characters.firstWhere((c) => c.id == 'penny');
    expect(penny.starsNeeded, 5); // The first to unlock.
    expect(unlockedBetween(0, penny.starsNeeded - 1), isEmpty);
    expect(unlockedBetween(penny.starsNeeded - 1, penny.starsNeeded), [penny]);
    expect(unlockedBetween(penny.starsNeeded, penny.starsNeeded + 1), isEmpty);
    expect(characters.map((c) => c.name), [
      'Zack',
      'Ruby',
      'Penny',
      'Benny',
      'Maple',
      'Yeti',
    ]);
    // Every id is different and, after the free ones, they get harder to
    // unlock.
    expect(characters.map((c) => c.id).toSet().length, characters.length);
    for (var i = 1; i < characters.length; i++) {
      if (characters[i].starsNeeded == 0) continue;
      expect(
        characters[i].starsNeeded,
        greaterThan(characters[i - 1].starsNeeded),
      );
    }
  });

  Future<RunStats> showResults(
    WidgetTester tester, {
    List<String> missed = const [],
    ValueNotifier<SavedTotals?>? saved,
    List<String>? spoken,
    void Function(String)? tapped,
    int courseLength = 4,
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final stats = RunStats(courseLength: courseLength);
    final words = [
      for (final m in missed) sampleWords.firstWhere((w) => w.word == m),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ResultsPanel(
            stats: stats,
            missedWords: () => words,
            saved: saved,
            onSpeak: (w) => spoken?.add(w),
            onPlayAgain: () => tapped?.call('Play Again'),
            onCharacters: () => tapped?.call('Characters'),
            onHome: () => tapped?.call('Home'),
          ),
        ),
      ),
    );
    return stats;
  }

  testWidgets('running out of lives: no stars, but a kind word', (
    tester,
  ) async {
    final stats = await showResults(tester, missed: ['knee']);
    expect(find.text('SO CLOSE!'), findsNothing); // Hidden until the end.
    stats
      ..recordWipeout()
      ..recordWipeout()
      ..recordWipeout()
      ..endRun();
    await tester.pumpAndSettle();
    expect(find.text('SO CLOSE!'), findsWidgets);
    expect(find.bySemanticsLabel('0 stars'), findsOneWidget);
    expect(find.textContaining('Out of lives'), findsNothing);
  });

  testWidgets('a great run gets three stars and the score and streak', (
    tester,
  ) async {
    final stats = await showResults(tester, courseLength: 8);
    for (var i = 0; i < 8; i++) {
      stats.recordCorrect();
    }
    stats.endRun();
    await tester.pumpAndSettle();
    expect(find.text('SUPERSTAR!'), findsWidgets);
    expect(find.bySemanticsLabel('3 stars'), findsOneWidget);
    expect(find.text('Best streak'), findsOneWidget);
    expect(find.text('${stats.score}'), findsWidgets);
    expect(find.text('+3'), findsWidgets);
    expect(find.text('Every word spelled right!'), findsOneWidget);
  });

  testWidgets('missed words are spelled right, tricky letters highlighted, '
      'with a speaker button each', (tester) async {
    final spoken = <String>[];
    final stats = await showResults(
      tester,
      missed: ['knee', 'write'],
      spoken: spoken,
    );
    stats
      ..recordCorrect()
      ..recordWipeout()
      ..recordWipeout()
      ..endRun();
    await tester.pumpAndSettle();

    expect(find.text("Let's practice these!"), findsOneWidget);
    final knee = tester.widget<RichText>(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText() == 'knee',
      ),
    );
    // The "kn" is its own orange piece.
    final pieces = (knee.text as TextSpan).children!.first as TextSpan;
    final tricky = pieces.children!.whereType<TextSpan>().firstWhere(
      (s) => s.text == 'kn',
    );
    expect(tricky.style?.color, isNot(pieces.style?.color));

    await tester.ensureVisible(find.bySemanticsLabel('Hear write'));
    await tester.tap(find.bySemanticsLabel('Hear write'));
    expect(spoken, ['write']);
  });

  testWidgets('the three buttons', (tester) async {
    final taps = <String>[];
    final stats = await showResults(tester, tapped: taps.add);
    stats.endRun();
    await tester.pumpAndSettle();
    for (final label in ['Play Again', 'Characters', 'Home']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(taps, ['Play Again', 'Characters', 'Home']);
  });

  testWidgets('a newly unlocked character gets a big reveal', (tester) async {
    final saved = ValueNotifier<SavedTotals?>(null);
    addTearDown(saved.dispose);
    final stats = await showResults(tester, saved: saved);
    stats
      ..recordCorrect()
      ..endRun();
    await tester.pumpAndSettle();
    expect(find.text('NEW FRIEND!'), findsNothing);

    final penny = characters.firstWhere((c) => c.id == 'penny');
    saved.value = SavedTotals(stars: 7, snowflakes: 30, unlocked: [penny]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('NEW FRIEND!'), findsWidgets);
    expect(find.text(penny.name), findsWidgets);

    await tester.tap(find.text('Yay!'));
    await tester.pump();
    expect(find.text('NEW FRIEND!'), findsNothing);
    expect(find.text('7 in all'), findsOneWidget); // Lifetime stars.
  });

  testWidgets('the characters screen shows what is locked', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: CharactersScreen(starBank: MemoryStarBank(7))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Zack'), findsOneWidget);
    expect(find.text('Ruby'), findsOneWidget);
    expect(find.text('Penny'), findsOneWidget); // 5 stars: unlocked.
    // Locked ones show who they are, and how close they are.
    expect(find.text('Benny'), findsOneWidget);
    expect(find.text('Yeti'), findsOneWidget);
    expect(find.textContaining('7 / 15'), findsOneWidget);
    expect(find.textContaining('7 / 50'), findsOneWidget);
    expect(find.text('7'), findsWidgets);
  });

  testWidgets('tapping Ruby or Zack picks who to ski as', (tester) async {
    addTearDown(() => AppSettings.characterId.value = characters.first.id);
    await tester.pumpWidget(
      MaterialApp(home: CharactersScreen(starBank: MemoryStarBank(0))),
    );
    await tester.pumpAndSettle();
    expect(AppSettings.character.name, 'Zack');
    await tester.tap(find.text('Ruby'));
    await tester.pumpAndSettle();
    expect(AppSettings.character.name, 'Ruby');
    expect(SkierSheet.folder, 'assets/characters/girl_skier/');
    expect(
      (await SharedPreferences.getInstance()).getString(
        'settings_character_v1',
      ),
      'ruby',
    );
    // A locked character can't be picked.
    await tester.tap(find.text('Penny'));
    await tester.pumpAndSettle();
    expect(AppSettings.character.name, 'Ruby');
    await tester.tap(find.text('Zack'));
    await tester.pumpAndSettle();
    expect(AppSettings.character.name, 'Zack');
  });

  test('every skier has a sheet with every animation, the same size', () {
    final zack = SkierSheet.loadedFor('assets/characters/skier/')!;
    // Each character's own tricks are theirs alone; the rest are shared.
    final own = {
      for (final c in characters)
        for (final t in c.tricks) t.frames,
    }..remove('backflip');
    Iterable<String> shared(SkierSheet s) =>
        s.animations.keys.where((k) => !own.contains(k));
    for (final folder in [
      'assets/characters/girl_skier/',
      'assets/characters/Penny/',
      'assets/characters/Benny/',
      'assets/characters/Maple/',
      'assets/characters/Yeti/',
    ]) {
      final other = SkierSheet.loadedFor(folder)!;
      expect(shared(other), shared(zack));
      for (final name in shared(zack)) {
        expect(other.animations[name]!.length, zack.animations[name]!.length);
      }
      expect(other.helmetWidth, zack.helmetWidth);
    }
  });
}
