import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_jump_spellers/data/characters.dart';
import 'package:ski_jump_spellers/logic/badges.dart';
import 'package:ski_jump_spellers/screens/widgets/snowball_prank.dart';

void main() {
  test('the throw shows packing, winding up, thrown, then waving', () {
    expect(SnowballThrow.frameAt(null), isNull);
    expect(SnowballThrow.frameAt(0.1), 0);
    expect(SnowballThrow.frameAt(SnowballThrow.windUp + 0.01), 1);
    expect(SnowballThrow.frameAt(SnowballThrow.thrown + 0.01), 2);
    expect(SnowballThrow.frameAt(SnowballThrow.backToWaving), isNull);
    expect(SnowballThrow.hit, greaterThan(SnowballThrow.thrown));
    expect(SnowballThrow.end, greaterThan(SnowballThrow.slide));
  });

  test('the splat sits, then slides down, drips longer and fades', () {
    final fresh = SnowballSplat.meltAt(SnowballThrow.hit);
    expect(fresh.opacity, 1);
    expect(fresh.slid, 0);
    expect(fresh.drip, 1);
    final sitting = SnowballSplat.meltAt(SnowballThrow.slide);
    expect(sitting.slid, 0);
    expect(sitting.opacity, 1);
    expect(sitting.drip, greaterThan(1));
    final melting = SnowballSplat.meltAt(
      (SnowballThrow.slide + SnowballThrow.end) / 2,
    );
    expect(melting.slid, greaterThan(0));
    expect(melting.drip, greaterThan(sitting.drip));
    final gone = SnowballSplat.meltAt(SnowballThrow.end);
    expect(gone.opacity, 0);
  });

  test('every character with waving pictures has three throwing ones', () {
    for (final c in characters.where((c) => c.waveFrames.isNotEmpty)) {
      expect(c.snowballFrames, hasLength(3), reason: c.name);
      expect(c.snowballFrames.first, contains('_snowball_1'));
    }
  });

  test('Snowball Surprise is a secret, given once', () async {
    final store = MemoryBadgeStore();
    final badge = await BadgeBook.awardNow(store, snowballSurpriseId);
    expect(badge?.name, 'Snowball Surprise');
    expect(badge!.secret, isTrue);
    expect(await BadgeBook.awardNow(store, snowballSurpriseId), isNull);
    expect((await store.levels())[snowballSurpriseId], 1);
  });

  testWidgets('left alone, a snowball comes; a touch starts the wait again', (
    tester,
  ) async {
    final store = MemoryBadgeStore();
    await tester.pumpWidget(
      MaterialApp(
        home: SnowballPrank(
          idleTime: const Duration(seconds: 2),
          badgeStore: store,
          child: const SizedBox.expand(child: Text('home')),
        ),
      ),
    );
    // A touch just before the wait is up starts it again.
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.tap(find.text('home'));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(SnowballThrow.time.value, isNull);

    // Then left alone: the throw.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 100));
    expect(SnowballThrow.time.value, isNotNull);

    // At the end, the secret badge.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(SnowballThrow.time.value, isNull);
    expect(find.text('Snowball Surprise'), findsWidgets);
    expect((await store.levels())[snowballSurpriseId], 1);
  });
}
