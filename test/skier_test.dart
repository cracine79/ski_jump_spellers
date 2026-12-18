import 'package:flame/game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/game/ski_game.dart';

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  testWidgets('skier is big: most of a lane wide', (tester) async {
    final game = SkiGame();
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
    await _frames(tester, 5);
    expect(game.skier.size.x, greaterThanOrEqualTo(game.laneWidth * 0.7));
  });

  testWidgets('skier leans into turns, then straightens up', (tester) async {
    final game = SkiGame();
    await tester.pumpWidget(MaterialApp(home: GameWidget(game: game)));
    await _frames(tester, 20);
    expect(game.skier.turn.abs(), lessThan(0.1));

    game.skier.moveLeft();
    await _frames(tester, 6);
    expect(game.skier.turn, lessThan(-0.3)); // Leaning left.

    await _frames(tester, 90);
    expect(game.skier.turn.abs(), lessThan(0.1)); // Straight again.

    game.skier.moveRight();
    await _frames(tester, 6);
    expect(game.skier.turn, greaterThan(0.3)); // Leaning right.
  });
}
