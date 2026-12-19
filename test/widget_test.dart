import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/logic/app_settings.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';
import 'package:ski_jump_spellers/screens/widgets/start_widgets.dart';

void main() {
  testWidgets('start screen shows the title and its buttons', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    expect(find.bySemanticsLabel('Ski Jump Spellers'), findsOneWidget);
    expect(find.bySemanticsLabel('PLAY'), findsOneWidget);
    expect(find.bySemanticsLabel('Characters'), findsOneWidget);
    expect(find.bySemanticsLabel('Settings'), findsOneWidget);
    expect(find.bySemanticsLabel('Sound on'), findsOneWidget);
    expect(find.bySemanticsLabel('Trophies'), findsOneWidget);
    // The debug button stays hidden until Debug mode is on.
    expect(find.byTooltip('Debug panel'), findsNothing);
  });

  testWidgets('the sound button turns sound effects and music off and on', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.tap(find.bySemanticsLabel('Sound on'));
    await tester.pump();
    expect(AppSettings.soundOn.value, isFalse);
    expect(AppSettings.musicOn.value, isFalse);
    expect(find.bySemanticsLabel('Sound off'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Sound off'));
    await tester.pump();
    expect(AppSettings.soundOn.value, isTrue);
    expect(AppSettings.musicOn.value, isTrue);
  });

  testWidgets('the sound button shows on while only the music is on', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => AppSettings.setAllSound(true));
    await AppSettings.setSoundOn(false);
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    expect(find.bySemanticsLabel('Sound on'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Sound on'));
    await tester.pump();
    expect(AppSettings.musicOn.value, isFalse);
    expect(find.bySemanticsLabel('Sound off'), findsOneWidget);
  });

  testWidgets('settings change the words per course', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(DebugTweaks.reset);
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.tap(find.bySemanticsLabel('Settings'));
    await tester.pumpAndSettle();
    final before = DebugTweaks.wordsPerCourse.value;
    await tester.tap(find.byTooltip('More words'));
    await tester.pump();
    expect(DebugTweaks.wordsPerCourse.value, before + 1);
    expect(find.text('${before + 1}'), findsOneWidget);
  });

  test('the skier waves 1-2-1-2, then rests on frame 1 for 2 seconds', () {
    // Frame numbers here count from 0: 0 is title_wave_1, 1 is title_wave_2.
    final frames = [for (var t = 0.15; t < 3.2; t += 0.3) IdleSkier.frameAt(t)];
    expect(frames.take(4), [0, 1, 0, 1]);
    expect(frames.skip(4), everyElement(0));
    // Then it starts again.
    expect(IdleSkier.frameAt(3.2 + 0.45), 1);
  });

  testWidgets('swiping moves the skier between lanes', (tester) async {
    final game = SkiGame();
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
    // Let the game load and run a few frames.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.skier.lane, 1);

    final center = tester.getCenter(find.byType(GameWidget<SkiGame>));

    await tester.dragFrom(center, const Offset(-120, 0));
    expect(game.skier.lane, 0);

    // Can't go further left than the left lane.
    await tester.dragFrom(center, const Offset(-120, 0));
    expect(game.skier.lane, 0);

    await tester.dragFrom(center, const Offset(120, 0));
    await tester.dragFrom(center, const Offset(120, 0));
    expect(game.skier.lane, 2);

    // After half a second the skier has slid into the right lane.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.skier.x, closeTo(game.laneCenterX(2), 2));
  });
}
