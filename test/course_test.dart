import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/confetti.dart';
import 'package:ski_jump_spellers/game/components/finish_line.dart';
import 'package:ski_jump_spellers/game/components/scenery.dart';
import 'package:ski_jump_spellers/game/course_finish.dart';
import 'package:ski_jump_spellers/game/jump_director.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/reaction.dart';
import 'package:ski_jump_spellers/logic/run_stats.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';

import 'fakes.dart';

/// A game with a silent voice and a short course.
Future<(SkiGame, WordFlow, FakeSounds)> _start(
  WidgetTester tester,
  RunStats stats,
) async {
  final sounds = FakeSounds();
  final flow = WordFlow(
    speaker: FakeSpeaker(),
    sounds: sounds,
    words: sampleWords,
    bannerLead: Duration.zero,
    pauseBeforeSentence: Duration.zero,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, stats: stats);
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  return (game, flow, sounds);
}

/// Runs frames until [done], steering onto the right (or a wrong) jump
/// whenever there is one.
Future<void> _play(
  WidgetTester tester,
  SkiGame game,
  bool Function() done, {
  bool right = true,
  void Function()? eachFrame,
  int maxFrames = 60 * 40,
}) async {
  for (var i = 0; i < maxFrames && !done(); i++) {
    final round = game.jumps.round;
    if (round != null && game.jumps.canSteer) {
      game.skier.lane = round.options
          .firstWhere((o) => o.isCorrect == right)
          .lane;
    }
    eachFrame?.call();
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(done(), isTrue, reason: 'timed out');
}

void main() {
  testWidgets('after the last word: through the finish arch to the results', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 2);
    final (game, flow, sounds) = await _start(tester, stats);

    await _play(tester, game, () => game.finish.started);
    await tester.pump(const Duration(microseconds: 16667)); // Arch added.
    expect(stats.wordsTried, 2);
    expect(flow.jumpCount, 2); // No third word.
    expect(flow.phase, JumpPhase.idle); // The word is cleared away.
    expect(game.descendants().whereType<FinishArch>(), hasLength(1));
    expect(game.descendants().whereType<FinishStripe>(), hasLength(1));
    expect(stats.ended, isFalse);

    // On the way: no scenery in the crowd's space, no more jumps.
    var archPriorityBefore = 0;
    await _play(
      tester,
      game,
      () => game.finish.crossed,
      eachFrame: () {
        for (final s in game.sceneryLayer.children.whereType<Scenery>()) {
          expect(game.finish.inClearSpace(s.worldZ), isFalse);
        }
        expect(game.jumps.stage, JumpStage.none);
        final arch = game.descendants().whereType<FinishArch>().firstOrNull;
        if (arch != null) archPriorityBefore = arch.priority;
      },
    );

    // Through the arch: confetti, cheering, arms up.
    await tester.pump(const Duration(microseconds: 16667));
    expect(game.skier.isCelebrating, isTrue);
    expect(game.reaction.mood, Mood.celebrating);
    expect(sounds.cheers, 1);
    expect(game.descendants().whereType<Confetti>(), hasLength(1));
    expect(archPriorityBefore, lessThan(game.skier.priority)); // Behind...
    await tester.pump(const Duration(milliseconds: 200));
    final arch = game.descendants().whereType<FinishArch>().first;
    expect(arch.priority, greaterThan(game.skier.priority)); // ...then over.

    // Then the results.
    await _play(tester, game, () => stats.ended, maxFrames: 60 * 4);
    expect(stats.finishedCourse, isTrue);
    expect(game.finish.stage, FinishStage.done);
    expect(flow.jumpCount, 2);
  });

  testWidgets('a wrong last word still finishes if lives are left', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 1, startingLives: 3);
    final (game, flow, _) = await _start(tester, stats);

    await _play(tester, game, () => stats.ended, right: false);
    expect(stats.lives, 2);
    expect(stats.finishedCourse, isTrue);
    expect(game.skier.isCelebrating, isTrue);
    expect(flow.jumpCount, 1);
  });

  testWidgets('running out of lives ends the run early, with no finish', (
    tester,
  ) async {
    final stats = RunStats(courseLength: 5, startingLives: 1);
    final (game, flow, sounds) = await _start(tester, stats);

    await _play(tester, game, () => stats.ended, right: false);
    expect(stats.wordsTried, 1);
    expect(stats.finishedCourse, isFalse);
    expect(game.finish.started, isFalse);
    expect(game.descendants().whereType<FinishArch>(), isEmpty);
    expect(sounds.cheers, 0);
    expect(flow.jumpCount, 1);
  });
}
