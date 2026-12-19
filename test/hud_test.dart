import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/screens/widgets/hud.dart';

void main() {
  testWidgets('lives, score and streak follow the run', (tester) async {
    final stats = RunStats(startingLives: 3);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              LivesRow(stats: stats),
              ScorePill(stats: stats),
              StreakMeter(stats: stats),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(SkierPortrait), findsNWidgets(3));
    expect(find.bySemanticsLabel('3 lives left'), findsOneWidget);
    expect(find.bySemanticsLabel('Score 0'), findsOneWidget);
    expect(find.bySemanticsLabel('0 snowflakes'), findsOneWidget);

    stats
      ..recordCorrect()
      ..recordCorrect()
      ..earnSnowflakes(3);
    await tester.pumpAndSettle();
    expect(stats.totalScore, stats.score + 6); // 3 snowflakes, 2 points each.
    expect(find.bySemanticsLabel('Score ${stats.totalScore}'), findsOneWidget);
    // Earned, but still flying up: the counter waits for them to arrive.
    expect(find.bySemanticsLabel('0 snowflakes'), findsOneWidget);
    stats.snowflakesArrived(3);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 snowflakes'), findsOneWidget);
    expect(find.text('${stats.totalScore}'), findsWidgets); // Counted up.
    expect(find.bySemanticsLabel('Streak 2'), findsOneWidget);

    stats.recordWipeout();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 lives left'), findsOneWidget);
    expect(find.bySemanticsLabel('Streak 0'), findsOneWidget);
    expect(find.byType(SkierPortrait), findsNWidgets(3)); // Lost one is greyed.
  });

  testWidgets('the head slides along the progress bar to the flag', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 4);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 300, child: CourseProgressBar(stats: stats)),
          ),
        ),
      ),
    );
    double headX() => tester.getCenter(find.byType(SkierPortrait)).dx;
    final start = headX();
    expect(find.bySemanticsLabel('0 of 4 words done'), findsOneWidget);

    stats.recordCorrect();
    await tester.pumpAndSettle();
    final quarter = headX();
    expect(quarter, greaterThan(start));
    expect(find.bySemanticsLabel('1 of 4 words done'), findsOneWidget);

    stats
      ..recordWipeout()
      ..recordCorrect()
      ..recordCorrect();
    await tester.pumpAndSettle();
    // Three times as far from the start as after one word.
    expect(headX() - start, closeTo((quarter - start) * 4, 1));
  });
}
