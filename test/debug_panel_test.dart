import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';

void main() {
  // The bug button only shows in debug mode.
  setUp(() => AppSettings.debugMode.value = true);
  tearDown(() {
    DebugTweaks.reset();
    AppSettings.debugMode.value = false;
  });

  testWidgets('the debug panel changes the words per course', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    // Tests run as a debug build, so the bug button is there.
    await tester.tap(find.byTooltip('Debug panel'));
    await tester.pumpAndSettle();
    expect(find.text('Words per course'), findsOneWidget);
    final wordsRow = find.ancestor(
      of: find.text('Words per course'),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(
        of: wordsRow.first,
        matching: find.text('${GameSettings.wordsPerCourse}'),
      ),
      findsOneWidget,
    );

    // The first row's buttons are the words per course.
    await tester.tap(find.byTooltip('More').first);
    await tester.tap(find.byTooltip('More').first);
    await tester.tap(find.byTooltip('Fewer').first);
    await tester.pump();
    expect(DebugTweaks.wordsPerCourse.value, GameSettings.wordsPerCourse + 1);
    expect(
      find.descendant(
        of: wordsRow.first,
        matching: find.text('${GameSettings.wordsPerCourse + 1}'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(DebugTweaks.wordsPerCourse.value, GameSettings.wordsPerCourse);
  });

  testWidgets("the course can't go below one word", (tester) async {
    DebugTweaks.wordsPerCourse.value = DebugTweaks.minWords;
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.tap(find.byTooltip('Debug panel'));
    await tester.pumpAndSettle();
    // Disabled: does nothing.
    await tester.tap(find.byTooltip('Fewer').first);
    await tester.pump();
    expect(DebugTweaks.wordsPerCourse.value, DebugTweaks.minWords);
  });

  /// Taps the "More" or "Fewer" button in the row labelled [label].
  Future<void> tapRow(WidgetTester tester, String label, String button) async {
    final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
    final target = find.descendant(
      of: row.first,
      matching: find.byTooltip(button),
    );
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pump();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.tap(find.byTooltip('Debug panel'));
    await tester.pumpAndSettle();
  }

  testWidgets('the debug panel changes the word hold times', (tester) async {
    await openPanel(tester);
    await tapRow(tester, 'Word stays after a right answer', 'More');
    await tapRow(tester, 'Word stays after a wrong answer', 'Fewer');
    expect(
      DebugTweaks.wordHoldCorrectTenths.value,
      (GameSettings.wordHoldAfterCorrect * 10).round() + 5,
    );
    expect(
      DebugTweaks.wordHoldWrongTenths.value,
      (GameSettings.wordHoldAfterWrong * 10).round() - 5,
    );
    expect(find.text('2.0s'), findsOneWidget); // Right: 1.5s + 0.5s.
    expect(find.text('2.5s'), findsOneWidget); // Wrong: 3.0s - 0.5s.
  });

  testWidgets('the debug panel changes the snowflake settings', (tester) async {
    await openPanel(tester);
    expect(find.text('Snowflakes'), findsOneWidget);
    await tapRow(tester, 'Speed-up by the finish (%)', 'More');
    await tapRow(tester, 'How often (0 = none)', 'Fewer');
    await tapRow(tester, 'Line length', 'More');
    await tapRow(tester, 'Pickup radius (% of a lane)', 'More');
    expect(DebugTweaks.endSpeedUp.value, GameSettings.endSpeedUp + 5);
    expect(
      DebugTweaks.snowflakeFrequency.value,
      GameSettings.snowflakeFrequency - 1,
    );
    expect(
      DebugTweaks.snowflakeLineLength.value,
      GameSettings.snowflakeLineLength + 1,
    );
    expect(
      DebugTweaks.snowflakePickupRadius.value,
      GameSettings.snowflakePickupRadius + 5,
    );

    await tester.ensureVisible(find.text('Reset'));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(
      DebugTweaks.snowflakePickupRadius.value,
      GameSettings.snowflakePickupRadius,
    );
  });

  testWidgets('the debug panel changes the obstacle settings', (tester) async {
    await openPanel(tester);
    for (final label in [
      'How many (0 = none)',
      'How busy by the finish',
      'Closest rows by the finish (start: 0.40)',
      'Hitbox (% of the picture)',
      'Slow-down after a hit (%)',
      'Snowflakes lost (% of the run\'s)',
      'Can\'t be hit again for',
    ]) {
      await tapRow(tester, label, 'More');
    }
    expect(DebugTweaks.obstacleDensity.value, GameSettings.obstacleDensity + 1);
    expect(
      DebugTweaks.obstacleEndTenths.value,
      (GameSettings.obstacleEndShare * 10).round() + 2,
    );
    expect(
      DebugTweaks.obstacleEndGapHundredths.value,
      (GameSettings.obstacleEndGap * 100).round() + 5,
    );
    expect(DebugTweaks.obstacleHitbox.value, GameSettings.obstacleHitbox + 5);
    expect(
      DebugTweaks.obstacleSlowdown.value,
      GameSettings.obstacleSlowdown + 5,
    );
    expect(
      DebugTweaks.snowflakeLossPercent.value,
      GameSettings.snowflakeLossPercent + 5,
    );
    expect(
      DebugTweaks.invincibleTenths.value,
      GameSettings.invincibleTenths + 5,
    );
    expect(find.text('1.5s'), findsWidgets); // Shown in seconds.
  });
}
