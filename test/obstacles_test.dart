import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/obstacles.dart';
import 'package:ski_jump_spellers/game/components/popup_text.dart';
import 'package:ski_jump_spellers/game/components/skier.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/theme.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/obstacle_planner.dart';
import 'package:ski_jump_spellers/logic/snowflake_bank.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/logic/star_bank.dart';
import 'package:ski_jump_spellers/screens/game_screen.dart';

import 'fakes.dart';

Future<void> _frames(
  WidgetTester tester,
  int n, {
  void Function()? eachFrame,
}) async {
  for (var i = 0; i < n; i++) {
    eachFrame?.call();
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// A quiet game: no jumps (the voice never finishes the first
/// announcement), and no obstacles or snowflakes except the test's own.
Future<(SkiGame, FakeSounds)> _quietGame(WidgetTester tester) async {
  DebugTweaks.obstacleDensity.value = 0;
  DebugTweaks.snowflakeFrequency.value = 0;
  final sounds = FakeSounds();
  final flow = WordFlow(
    speaker: FakeSpeaker()..hold = true,
    sounds: sounds,
    words: sampleWords,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, random: Random(4));
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  await _frames(tester, 30); // Settle in the middle lane.
  return (game, sounds);
}

void main() {
  tearDown(DebugTweaks.reset);

  testWidgets('a hit: stumble, slow down, lose snowflakes, keep lives', (
    tester,
  ) async {
    final (game, sounds) = await _quietGame(tester);
    final stats = game.stats
      ..recordCorrect()
      ..recordCorrect()
      ..earnSnowflakes(40)
      ..snowflakesArrived(40);
    final lives = stats.lives, streak = stats.streak;

    game.obstacles.addForTest(
      ObstacleKind.stump,
      lane: 1,
      z: game.traveled + 1.15,
    );
    await _frames(tester, 60 * 2); // Ski straight into it.
    expect(game.obstacles.hits, 1);
    expect(sounds.bonks, 1);
    expect(stats.lives, lives); // No life lost.
    expect(stats.streak, streak); // Streak kept.
    // 20% of 40 = 8 knocked loose (some may have been caught again).
    expect(stats.snowflakesEarned, inInclusiveRange(32, 39));
  });

  testWidgets('the moment of a hit: stumble, blink, slow, burst, -X', (
    tester,
  ) async {
    final (game, _) = await _quietGame(tester);
    game.stats
      ..earnSnowflakes(40)
      ..snowflakesArrived(40);
    game.obstacles.addForTest(
      ObstacleKind.rock,
      lane: 1,
      z: game.traveled + 1.1,
    );
    var frames = 0;
    while (game.obstacles.hits == 0 && frames++ < 120) {
      await _frames(tester, 1);
    }
    await _frames(tester, 1); // The burst joins the game.
    expect(game.skier.pose, SkierPose.stumble);
    expect(game.skier.isInvincible, isTrue);
    expect(game.obstacles.speedFactor, lessThan(1));
    expect(game.stats.snowflakesEarned, 32);
    expect(game.world.children.whereType<LooseSnowflake>(), hasLength(8));
    // A red "-8" floats up from the counter.
    final popups = game.world.children.whereType<PopupText>();
    expect(popups.map((p) => p.text), contains('-8'));
    expect(popups.firstWhere((p) => p.text == '-8').color, Palette.red);
    expect(
      game.world.children.whereType<SnowPuff>().length,
      greaterThanOrEqualTo(2), // The bonk's puff, and the rock's snow.
    );
  });

  testWidgets("can't be hit twice in a row; can be once it wears off", (
    tester,
  ) async {
    final (game, _) = await _quietGame(tester);
    final field = game.obstacles;
    field.addForTest(ObstacleKind.rock, lane: 1, z: game.traveled + 1.1);
    field.addForTest(ObstacleKind.stump, lane: 1, z: game.traveled + 1.2);
    await _frames(tester, 60);
    expect(field.hits, 1); // The second came during the blinking.

    await _frames(tester, 60); // Invincibility (1 s) is over.
    expect(game.skier.isInvincible, isFalse);
    field.addForTest(ObstacleKind.rock, lane: 1, z: game.traveled + 1.1);
    await _frames(tester, 60);
    expect(field.hits, 2);
  });

  testWidgets('a lane away is a miss, even for a wide snowman', (tester) async {
    final (game, _) = await _quietGame(tester);
    final field = game.obstacles;
    field.addForTest(ObstacleKind.snowman, lane: 0, z: game.traveled + 1.1);
    field.addForTest(ObstacleKind.log, lane: 2, z: game.traveled + 1.3);
    await _frames(tester, 90);
    expect(field.hits, 0);

    // Even with the hitbox the full size of the picture.
    DebugTweaks.obstacleHitbox.value = 100;
    field.addForTest(ObstacleKind.snowman, lane: 2, z: game.traveled + 1.1);
    await _frames(tester, 60);
    expect(field.hits, 0);
  });

  testWidgets('each obstacle reacts its own way', (tester) async {
    final (game, _) = await _quietGame(tester);
    final field = game.obstacles;
    Future<void> hit(ObstacleKind kind) async {
      final before = field.hits;
      field.addForTest(kind, lane: 1, z: game.traveled + 1.05);
      var frames = 0;
      while (field.hits == before && frames++ < 60) {
        await _frames(tester, 1);
      }
      await _frames(tester, 2);
    }

    await hit(ObstacleKind.snowman);
    expect(game.world.children.whereType<RollingHead>(), hasLength(1));
    await _frames(tester, 80); // Blinking over.

    await hit(ObstacleKind.ice);
    expect(game.skier.currentFrame, startsWith('spin360')); // Spin-out.
    await _frames(tester, 80);

    await hit(ObstacleKind.log);
    expect(game.skier.pose, SkierPose.stumble);
    // A bigger slow-down than the others.
    expect(
      game.obstacles.speedFactor,
      lessThan(1 - GameSettings.obstacleSlowdown / 100),
    );
    expect(field.hits, 3);
  });

  testWidgets('knocked-loose snowflakes can be caught again', (tester) async {
    final (game, sounds) = await _quietGame(tester);
    game.stats
      ..earnSnowflakes(100)
      ..snowflakesArrived(100);
    game.obstacles.addForTest(
      ObstacleKind.rock,
      lane: 1,
      z: game.traveled + 1.05,
    );
    await _frames(tester, 60 * 3);
    // 20 knocked loose; the skier, sitting still, catches a few.
    expect(game.stats.snowflakesEarned, greaterThan(80));
    expect(game.stats.snowflakesEarned, lessThan(100));
    expect(sounds.chimes, isNotEmpty);
    // After about 2 seconds the rest have faded away.
    expect(game.world.children.whereType<LooseSnowflake>(), isEmpty);
  });

  testWidgets('a whole run: fair rows, clear runways, never mid-air hits', (
    tester,
  ) async {
    DebugTweaks.obstacleDensity.value = 10;
    final flow = WordFlow(
      speaker: FakeSpeaker(),
      sounds: FakeSounds(),
      words: sampleWords,
      bannerLead: Duration.zero,
      pauseBeforeSentence: Duration.zero,
    );
    addTearDown(flow.dispose);
    final game = SkiGame(wordFlow: flow, random: Random(8));
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));

    var seen = 0;
    int? hitsAtTakeoff;
    await _frames(
      tester,
      60 * 40,
      eachFrame: () {
        final waiting = game.obstacles.waiting;
        seen = max(seen, waiting.length);
        // Never three in a row.
        final rows = <double, int>{};
        for (final o in waiting) {
          rows[o.z] = (rows[o.z] ?? 0) + 1;
        }
        expect(rows.values.every((n) => n <= 2), isTrue);
        // Nothing in the runway before the jumps.
        final base = game.jumps.baseZ;
        if (base != null && game.jumps.stage == JumpStage.approaching) {
          for (final o in waiting) {
            expect(o.z, lessThan(base - GameSettings.snowflakeRunway));
          }
        }
        // No hits in the air.
        if (game.jumps.stage == JumpStage.airborne) {
          hitsAtTakeoff ??= game.obstacles.hits;
          expect(game.obstacles.hits, hitsAtTakeoff);
        } else {
          hitsAtTakeoff = null;
        }
      },
    );
    expect(seen, greaterThan(0));
    expect(game.stats.wordsTried, greaterThan(1)); // Jumps happened.
  });

  testWidgets('lost snowflakes never come off the lifetime total', (
    tester,
  ) async {
    DebugTweaks.obstacleDensity.value = 0;
    DebugTweaks.snowflakeFrequency.value = 0;
    final bank = MemorySnowflakeBank(100);
    final flow = WordFlow(
      speaker: FakeSpeaker()..hold = true,
      sounds: FakeSounds(),
      words: sampleWords,
    );
    addTearDown(flow.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: GameScreen(
          starBank: MemoryStarBank(),
          wordFlow: flow,
          snowflakeBank: bank,
        ),
      ),
    );
    final game = (tester.widget(
      find.byWidgetPredicate((w) => w is GameWidget),
    ) as GameWidget<SkiGame>).game!;
    await _frames(tester, 10);
    game.stats.earnSnowflakes(10);
    game.obstacles.addForTest(
      ObstacleKind.rock,
      lane: game.skier.lane,
      z: game.traveled + 1.05,
    );
    await _frames(tester, 60 * 3);
    expect(game.obstacles.hits, 1);
    final earned = game.stats.snowflakesEarned;
    expect(earned, lessThanOrEqualTo(10)); // Some may be caught again.
    game.stats.endRun();
    await _frames(tester, 30);
    expect(await bank.total(), 100 + earned); // Added less, took nothing.
  });

  testWidgets('the slope speeds up near the finish', (tester) async {
    final (game, _) = await _quietGame(tester);
    expect(game.courseBoost, closeTo(1, 0.001));
    final startSpeed = game.scrollSpeed;
    // Answer all but the last word of the course.
    for (var i = 0; i < game.stats.courseLength - 1; i++) {
      game.stats.recordCorrect();
    }
    await _frames(tester, 60 * 8); // Let the boost ease in.
    final ratio = game.courseBoost;
    expect(ratio, greaterThan(1.25));
    expect(ratio, lessThanOrEqualTo(1 + GameSettings.endSpeedUp / 100));
    expect(game.scrollSpeed, greaterThan(startSpeed));
  });
}
