import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/snowflakes.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/game_settings.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/snowflake_bank.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';
import 'package:ski_jump_spellers/logic/star_bank.dart';
import 'package:ski_jump_spellers/screens/game_screen.dart';

import 'fakes.dart';

WordFlow _flow(FakeSounds sounds, {FakeSpeaker? speaker}) => WordFlow(
  speaker: speaker ?? FakeSpeaker(),
  sounds: sounds,
  words: sampleWords,
  bannerLead: Duration.zero,
  pauseBeforeSentence: Duration.zero,
);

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

void main() {
  // No obstacles in these tests: bumping into one would lose snowflakes
  // and throw the counts off. (Obstacles have their own tests.)
  setUp(() => DebugTweaks.obstacleDensity.value = 0);
  tearDown(DebugTweaks.reset);

  testWidgets('steering into snowflakes picks them up, chiming higher', (
    tester,
  ) async {
    DebugTweaks.snowflakeFrequency.value = 10;
    final sounds = FakeSounds();
    // No jumps (and no bonuses) in this test: the voice never finishes
    // the first announcement.
    final flow = _flow(sounds, speaker: FakeSpeaker()..hold = true);
    addTearDown(flow.dispose);
    final game = SkiGame(wordFlow: flow);
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
    await _frames(tester, 2);

    // Steer like a keen kid: always toward the nearest snowflake ahead.
    await _frames(
      tester,
      60 * 8,
      eachFrame: () {
        if (game.jumps.stage != JumpStage.none) return;
        final ahead =
            game.snowflakes.waiting
                .where((s) => s.z - game.traveled > 1.02)
                .toList()
              ..sort((a, b) => a.z.compareTo(b.z));
        if (ahead.isNotEmpty) game.skier.lane = ahead.first.lane.round();
      },
    );

    expect(game.stats.snowflakesEarned, greaterThan(5));
    expect(sounds.chimes, hasLength(game.stats.snowflakesEarned));
    // The chime climbs while the snowflakes come in a row.
    expect(sounds.chimes.first, 0);
    expect(sounds.chimes, contains(3));
    for (var i = 1; i < sounds.chimes.length; i++) {
      final step = sounds.chimes[i];
      expect(step == 0 || step == sounds.chimes[i - 1] + 1, isTrue);
    }
    // They fly up to the counter, which catches up once the last ones
    // have gone by.
    DebugTweaks.snowflakeFrequency.value = 0;
    await _frames(tester, 60 * 5);
    expect(game.stats.snowflakes, game.stats.snowflakesEarned);
  });

  testWidgets('a near miss still counts; a lane away does not', (tester) async {
    DebugTweaks.snowflakeFrequency.value = 0; // Only our own snowflakes.
    final game = SkiGame();
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
    await _frames(tester, 2);
    game.skier.lane = 0;
    await _frames(tester, 30); // Settle in the left lane.

    // With the 45% pickup radius: 40% of a lane to the side counts, 60%
    // doesn't, and nor does the far lane.
    final field = game.snowflakes;
    field.addForTest(lane: 0.4, z: game.traveled + 1.2);
    field.addForTest(lane: 0.6, z: game.traveled + 1.5);
    field.addForTest(lane: 2, z: game.traveled + 1.8);
    await _frames(tester, 60 * 4);
    expect(game.stats.snowflakesEarned, 1);

    // A bigger radius (from the debug panel) reaches further.
    DebugTweaks.snowflakePickupRadius.value = 70;
    field.addForTest(lane: 0.6, z: game.traveled + 1.2);
    await _frames(tester, 60 * 2);
    expect(game.stats.snowflakesEarned, 2);
  });

  testWidgets('with jumps coming: fair lines, a clear runway and a bonus', (
    tester,
  ) async {
    DebugTweaks.snowflakeFrequency.value = 10;
    final flow = _flow(FakeSounds());
    addTearDown(flow.dispose);
    final game = SkiGame(wordFlow: flow);
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));

    var rounds = 0, checkedLines = 0;
    final linesSeenBeforeZone = <int>{};
    int? earnedBeforeBonus;
    var bonusSeen = false, checkBurst = false;

    await _frames(
      tester,
      60 * 40,
      eachFrame: () {
        // The burst's snowflakes join the game a frame after they're made.
        if (checkBurst) {
          checkBurst = false;
          expect(
            game.world.children.whereType<FlyingSnowflake>().length,
            greaterThanOrEqualTo(GameSettings.snowflakeBonus),
          );
        }
        // The bonus: on a clean landing, a burst of snowflakes.
        if (game.jumps.stage == JumpStage.onRamp) {
          earnedBeforeBonus = game.stats.snowflakesEarned;
        }
        if (!bonusSeen &&
            earnedBeforeBonus != null &&
            game.jumps.stage == JumpStage.landed) {
          bonusSeen = true;
          rounds++;
          final streak = game.stats.streak;
          expect(
            game.stats.snowflakesEarned - earnedBeforeBonus!,
            GameSettings.snowflakeBonus +
                GameSettings.snowflakeBonusPerStreak * streak,
          );
          checkBurst = true;
        }
        final field = game.snowflakes;
        final zone = field.zone;
        if (zone == null) {
          linesSeenBeforeZone.addAll(field.waiting.map((s) => s.line));
          return;
        }
        // Head for the right jump (to see the bonus), lining up early.
        final round = game.jumps.round!;
        if (game.jumps.canSteer) {
          game.skier.lane = round.options.firstWhere((o) => o.isCorrect).lane;
        }
        // Nothing in the runway, or past it.
        for (final s in field.waiting) {
          expect(s.z, lessThan(zone.runwayStart));
        }
        // Every line planned once the answer was known is fair.
        final lines = <int, List<double>>{};
        for (final s in field.waiting) {
          if (linesSeenBeforeZone.contains(s.line)) continue;
          lines.putIfAbsent(s.line, () => []).add(s.lane);
        }
        for (final lanes in lines.values) {
          checkedLines++;
          expect(
            zone.isFair(lanes.first.round(), lanes.last.round()),
            isTrue,
            reason:
                '${lanes.first} → ${lanes.last}, answer ${zone.correctLane}',
          );
        }
      },
    );
    expect(rounds, 1);
    expect(checkedLines, greaterThan(10));
    game.wordFlow!.stop();
    await tester.pump(const Duration(seconds: 8)); // Let its timers finish.
  });

  testWidgets('the run adds its snowflakes to the lifetime total', (
    tester,
  ) async {
    final bank = MemorySnowflakeBank(100);
    final flow = _flow(FakeSounds());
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
    game.stats
      ..earnSnowflakes(12)
      ..endRun();
    await _frames(tester, 60);
    expect(await bank.total(), 112);
    expect(find.text('+12 snowflakes'), findsWidgets);
    expect(find.text('(112 in all)'), findsOneWidget);

    // Only once, however often the stats change afterwards.
    game.stats.snowflakesArrived(12);
    await _frames(tester, 10);
    expect(await bank.total(), 112);
  });
}
