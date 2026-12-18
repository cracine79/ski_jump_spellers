import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/sample_words.dart';
import 'package:ski_jump_spellers/game/components/landing.dart';
import 'package:ski_jump_spellers/game/debug_tweaks.dart';
import 'package:ski_jump_spellers/game/landing_sheet.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';
import 'package:ski_jump_spellers/logic/word_flow.dart';

import 'fakes.dart';

/// A game with no jumps (the voice never finishes the first line).
Future<SkiGame> _quietGame(WidgetTester tester) async {
  DebugTweaks.obstacleDensity.value = 0;
  DebugTweaks.snowflakeFrequency.value = 0;
  final flow = WordFlow(
    speaker: FakeSpeaker()..hold = true,
    sounds: FakeSounds(),
    words: sampleWords,
  );
  addTearDown(flow.dispose);
  final game = SkiGame(wordFlow: flow, random: Random(2));
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  return game;
}

void main() {
  tearDown(DebugTweaks.reset);

  test('a random good run or hazard, never the same hazard twice in a row', () {
    final random = Random(1);
    final seen = <LandingKind>{};
    LandingKind? last;
    for (var i = 0; i < 200; i++) {
      final good = i.isEven;
      final kind = LandingKind.next(good: good, last: last, random: random);
      expect(kind.isGood, good);
      expect(kind, isNot(last));
      seen.add(kind);
      if (!good) last = kind;
    }
    expect(seen, LandingKind.values.toSet()); // Every landing turns up.
  });

  test('the flags run is only used for the middle lane', () {
    final random = Random(2);
    final middle = <LandingKind>{};
    for (var i = 0; i < 100; i++) {
      expect(
        LandingKind.next(good: true, random: random, lane: 0),
        LandingKind.chevrons,
      );
      expect(
        LandingKind.next(good: true, random: random, lane: 2),
        LandingKind.chevrons,
      );
      middle.add(LandingKind.next(good: true, random: random, lane: 1));
    }
    expect(middle, {LandingKind.chevrons, LandingKind.flags});
  });

  test('every hazard has a sound; the sheet has every picture', () {
    for (final kind in LandingKind.hazards) {
      expect(kind.sound, isNotNull, reason: kind.name);
    }
    final sheet = LandingSheet.loaded!;
    for (final kind in LandingKind.values) {
      expect(sheet.frame(kind).width, sheet.pixelsPerLane);
    }
  });

  testWidgets('each hazard: its own reaction, then back up and skiing', (
    tester,
  ) async {
    final game = await _quietGame(tester);
    final skier = game.skier;
    for (final kind in LandingKind.hazards) {
      skier.hazardLanding(kind);
      expect(skier.isWipingOut, isTrue, reason: kind.name);
      var buried = false, tangled = false;
      var frames = 0;
      while (skier.isWipingOut && frames < 60 * 4) {
        await tester.pump(const Duration(microseconds: 16667));
        buried |= skier.isBuried;
        tangled |= skier.isTangled;
        frames++;
      }
      expect(skier.isWipingOut, isFalse, reason: '${kind.name} never ended');
      expect(frames / 60, inInclusiveRange(1.0, 3.0), reason: kind.name);
      expect(buried, kind == LandingKind.powder, reason: kind.name);
      expect(tangled, kind == LandingKind.fence, reason: kind.name);
      await tester.pump(const Duration(seconds: 1)); // Settle.
    }
  });

  testWidgets('landings draw, stay on the slope, and scroll away', (
    tester,
  ) async {
    final game = await _quietGame(tester);
    final sheet = LandingSheet.loaded!;
    final z = game.traveled + 1.2;
    final good = LandingPatch.forLane(game, sheet, LandingKind.chevrons, 2, z);
    final hazard = LandingPatch.forLane(game, sheet, LandingKind.pond, 0, z);
    // The good run fills the slope; the hazard is wide but stays on it,
    // and covers its lane.
    expect(good.centerX, 0);
    expect(hazard.centerX - hazard.width / 2, closeTo(-game.pisteHalfWidth, 1));
    expect(
      (game.laneWorldX(0) - hazard.centerX).abs(),
      lessThan(hazard.width / 2),
    );
    game.sceneryLayer.addAll([good, hazard]);
    await tester.pump(const Duration(microseconds: 16667));
    expect(game.descendants().whereType<LandingPatch>(), hasLength(2));
    for (var i = 0; i < 60 * 10; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(game.descendants().whereType<LandingPatch>(), isEmpty);
  });
}
