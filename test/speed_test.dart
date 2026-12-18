import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/obstacle_planner.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/screens/widgets/hud.dart';

import 'fakes.dart';

Future<SkiGame> _game(WidgetTester tester, {RunStats? stats}) async {
  final flow = WordFlow(
    speaker: FakeSpeaker(),
    sounds: FakeSounds(),
    words: sampleWords,
    bannerLead: Duration.zero,
    pauseBeforeSentence: Duration.zero,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, stats: stats);
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  await tester.pump();
  return game;
}

Future<void> _until(
  WidgetTester tester,
  bool Function() done, {
  int maxFrames = 60 * 20,
  void Function()? eachFrame,
}) async {
  for (var i = 0; i < maxFrames && !done(); i++) {
    eachFrame?.call();
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(done(), isTrue, reason: 'timed out');
}

Future<void> _finish(WidgetTester tester, SkiGame game) async {
  // Take the game off screen (so it can't start another word), then let
  // the word flow's timers finish.
  game.wordFlow!.stop();
  await tester.pumpWidget(const SizedBox());
  game.wordFlow!.stop();
  await tester.pump(const Duration(seconds: 8));
}

/// Takes the right jump; returns once landed.
Future<void> _rightJump(WidgetTester tester, SkiGame game) async {
  await _until(tester, () => game.jumps.stage == JumpStage.approaching);
  final correct = game.jumps.round!.options.firstWhere((o) => o.isCorrect);
  await _until(
    tester,
    () => game.jumps.stage == JumpStage.landed,
    eachFrame: () {
      if (game.jumps.canSteer) game.skier.lane = correct.lane;
    },
  );
}

void main() {
  tearDown(DebugTweaks.reset);

  test('pace nudges stay inside the limits; best jump and speed kept', () {
    final stats = RunStats();
    stats.nudgePace(0.005);
    expect(stats.pace, closeTo(1.005, 1e-9));
    stats.nudgePace(-5);
    expect(stats.pace, stats.minPace);
    stats.nudgePace(5);
    expect(stats.pace, stats.maxPace);

    stats
      ..recordJump(40)
      ..recordJump(30)
      ..recordSpeed(25)
      ..recordSpeed(20);
    expect(stats.longestJump, 40);
    expect(stats.topSpeed, 25);
  });

  testWidgets('the speed limit starts low and rises to the top by the end', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 4);
    final game = await _game(tester, stats: stats);
    expect(game.speedLimit, closeTo(GameSettings.speedLimitAtStart, 0.01));

    // However good the pace, no faster than the limit at the start.
    stats.nudgePace(5);
    expect(game.normalSpeed, lessThanOrEqualTo(game.speedLimit + 1e-9));

    // Halfway through, the limit has eased up to halfway.
    stats
      ..recordCorrect()
      ..recordCorrect();
    for (var i = 0; i < 60 * 8; i++) {
      game.update(1 / 60);
    }
    const halfway =
        GameSettings.speedLimitAtStart +
        (GameSettings.topSpeed - GameSettings.speedLimitAtStart) / 2;
    expect(game.speedLimit, closeTo(halfway, 0.02));
    await _finish(tester, game);
  });

  testWidgets('a perfect pace near the finish reaches the top speed', (
    tester,
  ) async {
    // No bumps or snowflakes changing the pace.
    DebugTweaks.obstacleDensity.value = 0;
    DebugTweaks.snowflakeFrequency.value = 0;
    final stats = RunStats(courseLength: 10);
    final game = await _game(tester, stats: stats);
    for (var i = 0; i < 10; i++) {
      stats.recordCorrect();
    }
    for (var i = 0; i < 60 * 10; i++) {
      game.update(1 / 60);
    }
    expect(game.normalSpeed, closeTo(GameSettings.topSpeed, 0.03));
    await _finish(tester, game);
  });

  testWidgets('never slows down as the jumps come in', (tester) async {
    final game = await _game(tester);
    var last = 0.0;
    // From far out of sight, all the way in to takeoff.
    for (var d = game.farDepth + 1; d >= 0.9; d -= 0.01) {
      final speed = game.speedForJumpDepth(d);
      expect(speed, greaterThanOrEqualTo(last - 1e-9), reason: 'at depth $d');
      expect(speed, greaterThanOrEqualTo(1));
      last = speed;
    }
    expect(last, closeTo(GameSettings.takeoffSpeed, 1e-9));
    await _finish(tester, game);
  });

  testWidgets('snowflakes add a pinch of pace; a bump takes some off', (
    tester,
  ) async {
    DebugTweaks.obstacleDensity.value = 0;
    DebugTweaks.snowflakeFrequency.value = 0;
    final stats = RunStats();
    final game = await _game(tester, stats: stats);
    await tester.pump(const Duration(milliseconds: 100));

    game.snowflakes.collectAt(Offset.zero);
    expect(stats.pace, closeTo(1.005, 1e-9));

    game.obstacles.addForTest(
      ObstacleKind.rock,
      lane: game.skier.lane,
      z: game.traveled + 1.05,
    );
    await _until(tester, () => game.obstacles.hits == 1, maxFrames: 120);
    expect(stats.pace, closeTo(0.955, 1e-9));
    await _finish(tester, game);
  });

  // The first jump test's distance, for the second to beat.
  var slowFeet = 0;

  testWidgets('a clean jump measures its distance', (tester) async {
    DebugTweaks.obstacleDensity.value = 0;
    final stats = RunStats();
    final game = await _game(tester, stats: stats);
    await _rightJump(tester, game);
    slowFeet = game.jumps.jumpFeet;
    expect(game.jumps.airTime, closeTo(GameSettings.airTimeSlow, 0.05));
    expect(slowFeet, greaterThan(10));
    expect(stats.longestJump, slowFeet);
    expect(stats.topSpeed, greaterThan(GameSettings.mphAtNormal));
    await _finish(tester, game);
  });

  testWidgets('a faster jump stays up longer and goes further', (tester) async {
    DebugTweaks.obstacleDensity.value = 0;
    DebugTweaks.speedLimitStartTenths.value = 25;
    final stats = RunStats()..nudgePace(5);
    final game = await _game(tester, stats: stats);
    await _rightJump(tester, game);
    expect(game.jumps.airTime, greaterThan(GameSettings.airTimeSlow + 0.1));
    expect(slowFeet, greaterThan(0));
    expect(game.jumps.jumpFeet, greaterThan(slowFeet * 1.5));
    await _finish(tester, game);
  });

  testWidgets('the speedometer shows the speed in mph', (tester) async {
    final mph = ValueNotifier<double>(20);
    addTearDown(mph.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: Speedometer(mph: mph)),
        ),
      ),
    );
    expect(find.bySemanticsLabel('20 miles per hour'), findsOneWidget);
    mph.value = 48.6;
    await tester.pump();
    expect(find.bySemanticsLabel('49 miles per hour'), findsOneWidget);
  });
}
