import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/logic/high_scores.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/screens/trophies_screen.dart';
import 'package:ski_jump_spellers/screens/widgets/results_panel.dart';

HighScore _run(int score, {int words = 10, int day = 1, int stars = 2}) =>
    HighScore(
      score: score,
      words: words,
      characterId: 'zack',
      date: DateTime(2026, 12, day),
      stars: stars,
    );

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('each number of words has its board', () {
    expect(ScoreBoard.forWords(5), ScoreBoard.short);
    expect(ScoreBoard.forWords(9), ScoreBoard.short);
    expect(ScoreBoard.forWords(10), ScoreBoard.medium);
    expect(ScoreBoard.forWords(14), ScoreBoard.medium);
    expect(ScoreBoard.forWords(15), ScoreBoard.long);
    expect(ScoreBoard.forWords(20), ScoreBoard.long);
    expect(ScoreBoard.short.wordsText, '5–9 words');
  });

  test('a board keeps its best 5, and says where a new run placed', () async {
    final store = MemoryHighScoreStore();
    expect(await HighScores.add(store, _run(500)), 1);
    expect(await HighScores.add(store, _run(900)), 1);
    expect(await HighScores.add(store, _run(700)), 2);
    expect(await HighScores.add(store, _run(300)), 4);
    expect(await HighScores.add(store, _run(100)), 5);
    // Full: too low to get on, then good enough to knock one off.
    expect(await HighScores.add(store, _run(50)), isNull);
    expect(await HighScores.add(store, _run(800)), 2);

    final board = HighScores.top(await store.load(), ScoreBoard.medium);
    expect(board.map((s) => s.score), [900, 800, 700, 500, 300]);
  });

  test('boards are separate, and nothing scores nothing', () async {
    final store = MemoryHighScoreStore();
    for (var i = 1; i <= 5; i++) {
      await HighScores.add(store, _run(1000 * i, words: 15));
    }
    // A low score on a short course is still #1 on the Short board.
    expect(await HighScores.add(store, _run(200, words: 5)), 1);
    expect(await HighScores.add(store, _run(0, words: 5)), isNull);
    final all = await store.load();
    expect(HighScores.top(all, ScoreBoard.long), hasLength(5));
    expect(HighScores.top(all, ScoreBoard.short).single.score, 200);
    expect(HighScores.top(all, ScoreBoard.medium), isEmpty);
  });

  test('a tie goes to whoever got there first', () async {
    final store = MemoryHighScoreStore([_run(500, day: 1)]);
    expect(await HighScores.add(store, _run(500, day: 2)), 2);
  });

  test('high scores are saved on the device', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DeviceHighScoreStore();
    await HighScores.add(store, _run(640, words: 12, stars: 3));
    final loaded = await DeviceHighScoreStore().load();
    expect(loaded.single.score, 640);
    expect(loaded.single.words, 12);
    expect(loaded.single.stars, 3);
    expect(loaded.single.characterId, 'zack');
    expect(loaded.single.date, DateTime(2026, 12, 1));
  });

  testWidgets('the high scores tab shows each board, swiping between them', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: TrophiesScreen(
          highScoreStore: MemoryHighScoreStore([
            _run(900, day: 18),
            _run(400),
            _run(300, words: 5),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('High Scores'));
    await tester.pumpAndSettle();

    // Opens on Short: the default is 5 words.
    expect(find.text('SHORT'), findsWidgets);
    expect(find.text('300'), findsWidgets);
    expect(find.text('Your score here!'), findsNWidgets(4));

    // The arrow goes to the Medium board.
    await tester.tap(find.bySemanticsLabel('Longer courses'));
    await tester.pumpAndSettle();
    expect(find.text('MEDIUM'), findsWidgets);
    expect(
      find.bySemanticsLabel('Number 1: 900 points, Zack, 10 words, Dec 18'),
      findsOneWidget,
    );
    expect(find.text('Your score here!'), findsNWidgets(3));

    // Swipe to reach Long, which is empty.
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('LONG'), findsWidgets);
    expect(find.text('Your score here!'), findsNWidgets(5));
  });

  testWidgets('the results say when a run makes the board', (tester) async {
    _phone(tester);
    final saved = ValueNotifier<SavedTotals?>(null);
    addTearDown(saved.dispose);
    final stats = RunStats(courseLength: 10);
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
    expect(find.text('NEW HIGH SCORE!'), findsNothing);

    saved.value = const SavedTotals(stars: 1, snowflakes: 0, highScorePlace: 1);
    await tester.pumpAndSettle();
    expect(find.text('NEW HIGH SCORE!'), findsWidgets);
    expect(find.text('on the Medium board (10–14 words)'), findsOneWidget);

    saved.value = const SavedTotals(stars: 1, snowflakes: 0, highScorePlace: 3);
    await tester.pumpAndSettle();
    expect(find.text('#3 HIGH SCORE!'), findsWidgets);
  });

  test('initials are 3 letters, and rude ones are blocked', () {
    expect(Initials.clean('c.j-r!x'), 'CJR');
    expect(Initials.isAllowed('CJR'), isTrue);
    expect(Initials.isAllowed('CJ'), isTrue); // 1 or 2 letters are fine.
    expect(Initials.isAllowed('Z'), isTrue);
    expect(Initials.isAllowed(''), isFalse);
    expect(Initials.isAllowed('ABCD'), isFalse);
    expect(Initials.isAllowed('cjr'), isFalse); // Must be upper case.
    expect(Initials.isAllowed('ASS'), isFalse);
    expect(Initials.isAllowed('POP'), isTrue);
  });

  test('initials go on the right run, saved and remembered', () async {
    SharedPreferences.setMockInitialValues({});
    final store = DeviceHighScoreStore();
    final mine = _run(700, day: 5);
    await HighScores.add(store, _run(900, day: 1));
    await HighScores.add(store, mine);
    await HighScores.setInitials(store, mine, 'CJR');

    final board = HighScores.top(
      await DeviceHighScoreStore().load(),
      ScoreBoard.medium,
    );
    expect(board.map((s) => s.initials), ['', 'CJR']);
    expect(await DeviceHighScoreStore().lastInitials(), 'CJR');
  });

  Future<List<String>> showEntry(
    WidgetTester tester, {
    String last = '',
  }) async {
    _phone(tester);
    final saved = ValueNotifier<SavedTotals?>(null);
    addTearDown(saved.dispose);
    final stats = RunStats(courseLength: 10);
    final typed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ResultsPanel(
            stats: stats,
            saved: saved,
            onInitials: typed.add,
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
      snowflakes: 0,
      highScorePlace: 2,
      lastInitials: last,
    );
    await tester.pumpAndSettle();
    return typed;
  }

  testWidgets('a high score asks for initials on the letter keys', (
    tester,
  ) async {
    final typed = await showEntry(tester);
    expect(find.text('Enter your initials!'), findsOneWidget);
    expect(find.text('#2 HIGH SCORE!'), findsWidgets);

    // Save waits for at least one letter.
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.pump();
    expect(typed, isEmpty);
    await tester.tap(find.bySemanticsLabel('A'));
    await tester.tap(find.bySemanticsLabel('B'));
    await tester.pump();

    // A mistake, fixed with Delete.
    await tester.tap(find.bySemanticsLabel('X'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.tap(find.bySemanticsLabel('C'));
    await tester.pump();
    expect(find.bySemanticsLabel('Letter 3: C'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(typed, ['ABC']);
    expect(find.text('Enter your initials!'), findsNothing);
    expect(
      find.text('ABC · on the Medium board (10–14 words)'),
      findsOneWidget,
    );
  });

  testWidgets('one letter is enough', (tester) async {
    final typed = await showEntry(tester);
    await tester.tap(find.bySemanticsLabel('Z'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(typed, ['Z']);
    expect(find.text('Z · on the Medium board (10–14 words)'), findsOneWidget);
  });

  testWidgets('last time\'s initials are filled in; rude ones are refused', (
    tester,
  ) async {
    final typed = await showEntry(tester, last: 'ASX');
    expect(find.bySemanticsLabel('Letter 1: A'), findsOneWidget);
    // Change the last letter to make a blocked word.
    await tester.tap(find.bySemanticsLabel('Letter 3: X'));
    await tester.tap(find.bySemanticsLabel('S'));
    await tester.pump();
    expect(find.text('Try different letters!'), findsOneWidget);
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.pump();
    expect(typed, isEmpty);

    // Skip leaves it without initials.
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your initials!'), findsNothing);
    expect(typed, isEmpty);
  });

  testWidgets('the boards show initials beside the score', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: TrophiesScreen(
          initialTab: TrophiesTab.highScores,
          highScoreStore: MemoryHighScoreStore([
            HighScore(
              score: 900,
              words: 5,
              characterId: 'yeti',
              date: DateTime(2026, 12, 18),
              initials: 'CJR',
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Number 1: CJR, 900 points, Yeti, 5 words, Dec 18'),
      findsOneWidget,
    );
  });
}
