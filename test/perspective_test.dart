import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/game/components/scenery.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';

Future<SkiGame> _startGame(WidgetTester tester, {int frames = 60}) async {
  final game = SkiGame();
  await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  return game;
}

void main() {
  testWidgets(
    'perspective: depth 1 is the skier, farther is smaller and higher',
    (tester) async {
      final game = await _startGame(tester, frames: 2);
      expect(game.yAtDepth(1), closeTo(game.skierY, 0.001));
      expect(game.depthAtY(game.skierY), closeTo(1, 0.001));
      // Something twice as far away is higher up the screen and half as wide.
      expect(game.yAtDepth(2), lessThan(game.yAtDepth(1)));
      final at1 = game.screenX(100, 1) - game.size.x / 2;
      final at2 = game.screenX(100, 2) - game.size.x / 2;
      expect(at2, closeTo(at1 / 2, 0.001));
      // Lane centres at the skier match the lane positions.
      expect(game.laneCenterX(1), closeTo(game.size.x / 2, 0.001));
    },
  );

  testWidgets('scenery fills both sides but never sits on the run', (
    tester,
  ) async {
    final game = await _startGame(tester, frames: 300); // ~5 seconds.
    final layer = game.world.children.whereType<SceneryLayer>().single;
    final items = layer.children.whereType<Scenery>().toList();
    expect(items.where((s) => s.worldX < 0), isNotEmpty);
    expect(items.where((s) => s.worldX > 0), isNotEmpty);
    for (final s in items) {
      final innerEdge = s.worldX.abs() - s.size.x / 2;
      expect(
        innerEdge,
        greaterThanOrEqualTo(game.pisteHalfWidth),
        reason: '${s.runtimeType} at x=${s.worldX}',
      );
    }
  });

  testWidgets('scenery grows as it gets closer', (tester) async {
    final game = await _startGame(tester, frames: 5);
    final layer = game.world.children.whereType<SceneryLayer>().single;
    final s = layer.children.whereType<Scenery>().reduce(
      (a, b) => a.worldZ > b.worldZ ? a : b,
    ); // The farthest one.
    final before = s.scale.x;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.scale.x, greaterThan(before));
  });
}
