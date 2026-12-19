import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ski_jump_spellers/game/obstacle_sheet.dart';
import 'package:ski_jump_spellers/game/theme.dart';
import 'package:ski_jump_spellers/logic/obstacle_planner.dart';
import 'package:ski_jump_spellers/screens/start_layout.dart';
import 'package:ski_jump_spellers/logic/snowflake_bank.dart';
import 'package:ski_jump_spellers/logic/themes.dart';
import 'package:ski_jump_spellers/screens/shop_screen.dart';
import 'package:ski_jump_spellers/screens/start_screen.dart';

void main() {
  tearDown(() => ActiveTheme.current.value = classicTheme);

  group('ThemeShop', () {
    test('the classic theme is free and owned from the start', () {
      expect(classicTheme.free, isTrue);
      expect(ThemeShop.owns({}, classicTheme), isTrue);
      expect(ThemeShop.owns({}, northernLightsTheme), isFalse);
      expect(northernLightsTheme.price, 1000);
    });

    test('snowflakes to spend are the lifetime total minus what was spent', () {
      expect(ThemeShop.balance(lifetime: 800, spent: 500), 300);
      expect(ThemeShop.balance(lifetime: 100, spent: 500), 0);
    });

    test('buying needs enough snowflakes', () async {
      final store = MemoryThemeStore();
      final result = await ThemeShop.buy(
        store,
        northernLightsTheme,
        lifetime: 499,
      );
      expect(result, BuyResult.notEnough);
      expect(await store.spent(), 0);
      expect(ActiveTheme.current.value, classicTheme);
    });

    test('buying spends the price and puts the theme in use', () async {
      final store = MemoryThemeStore();
      final result = await ThemeShop.buy(
        store,
        northernLightsTheme,
        lifetime: 1120,
      );
      expect(result, BuyResult.bought);
      expect(await store.spent(), 1000);
      expect(await store.owned(), contains('northern_lights'));
      expect(await store.selected(), 'northern_lights');
      expect(ActiveTheme.current.value, northernLightsTheme);
      expect(Scene.snow, northernLightsTheme.colors.snow);

      // Buying it again costs nothing more.
      expect(
        await ThemeShop.buy(store, northernLightsTheme, lifetime: 1120),
        BuyResult.alreadyOwned,
      );
      expect(await store.spent(), 1000);
    });

    test('only owned themes can be used', () async {
      final store = MemoryThemeStore();
      expect(await ThemeShop.use(store, northernLightsTheme), isFalse);
      expect(ActiveTheme.current.value, classicTheme);
      await store.recordPurchase('northern_lights', 500);
      expect(await ThemeShop.use(store, northernLightsTheme), isTrue);
      expect(await ThemeShop.use(store, classicTheme), isTrue);
      expect(ActiveTheme.current.value, classicTheme);
      expect(Scene.snow, Palette.snow);
    });

    test('loading puts the saved theme back, if it is owned', () async {
      await ThemeShop.load(
        MemoryThemeStore(
          owned: {'northern_lights'},
          selected: 'northern_lights',
        ),
      );
      expect(ActiveTheme.current.value, northernLightsTheme);
      await ThemeShop.load(MemoryThemeStore(selected: 'northern_lights'));
      expect(ActiveTheme.current.value, classicTheme);
      await ThemeShop.load(MemoryThemeStore(selected: 'gone'));
      expect(ActiveTheme.current.value, classicTheme);
    });

    test('the device store remembers purchases and the choice', () async {
      SharedPreferences.setMockInitialValues({});
      final store = DeviceThemeStore();
      await store.recordPurchase('northern_lights', 500);
      await store.select('northern_lights');
      final again = DeviceThemeStore();
      expect(await again.owned(), {'northern_lights'});
      expect(await again.selected(), 'northern_lights');
      expect(await again.spent(), 500);
    });

    test('prices go up through the Shop, and every id is different', () {
      expect([for (final t in allThemes) t.price], [0, 1000, 2000, 3000]);
      expect({for (final t in allThemes) t.id}.length, allThemes.length);
    });

    test('every theme picture covers the screen with its hill top where '
        'the classic one is', () {
      for (final size in const [
        Size(375, 667),
        Size(393, 852),
        Size(440, 956),
        Size(820, 1180),
        Size(1032, 1376),
      ]) {
        final classic = StartLayout(size, const EdgeInsets.only(top: 50));
        for (final t in allThemes) {
          final l = StartLayout(
            size,
            const EdgeInsets.only(top: 50),
            art: t.art,
          );
          final why = '${t.id} on $size';
          expect(l.crestY, closeTo(classic.crestY, 0.01), reason: why);
          expect(
            l.backgroundTop + l.art.crest * l.backgroundHeight,
            closeTo(l.crestY, 0.01),
            reason: why,
          );
          expect(l.backgroundTop, lessThanOrEqualTo(0.01), reason: why);
          expect(
            l.backgroundTop + l.backgroundHeight,
            greaterThanOrEqualTo(size.height - 0.01),
            reason: why,
          );
          expect(l.backgroundWidth, greaterThanOrEqualTo(size.width - 0.01));
        }
      }
    });
  });

  testWidgets('each theme\'s obstacles load, with a bumped version of each', (
    tester,
  ) async {
    await tester.runAsync(() async {
      expect(await ObstacleSheet.forTheme('classic'), isNull);
      final want = {
        'northern_lights': [
          ObstacleKind.snowman,
          ObstacleKind.rock,
          ObstacleKind.stump,
        ],
        'candyland': [
          ObstacleKind.snowman,
          ObstacleKind.rock,
          ObstacleKind.slowSign,
        ],
        'dinosaur': [ObstacleKind.rock, ObstacleKind.log, ObstacleKind.snowman],
      };
      for (final e in want.entries) {
        final sheet = await ObstacleSheet.forTheme(e.key);
        expect(sheet, isNotNull, reason: e.key);
        expect(sheet!.frames.keys.toSet(), {
          for (final k in e.value) ...[k.frame, '${k.frame}_hit'],
        }, reason: e.key);
      }
    });
  });

  group('Shop screen', () {
    Future<void> open(
      WidgetTester tester, {
      required int lifetime,
      ThemeStore? store,
    }) async {
      // A tall screen, so both cards fit.
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: ShopScreen(
            snowflakeBank: MemorySnowflakeBank(lifetime),
            themeStore: store ?? MemoryThemeStore(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the snowflakes and a price when there are too few', (
      tester,
    ) async {
      await open(tester, lifetime: 120);
      expect(find.bySemanticsLabel('120 snowflakes'), findsOneWidget);
      expect(find.text('Northern Lights'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Northern Lights costs 1000 snowflakes. Keep collecting!',
        ),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('In Use'), findsOneWidget);
    });

    testWidgets('buying asks first, then spends and uses the theme', (
      tester,
    ) async {
      final store = MemoryThemeStore();
      await open(tester, lifetime: 1150, store: store);
      await tester.tap(
        find.bySemanticsLabel('Buy Northern Lights for 1000 snowflakes'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Buy Northern Lights?'), findsOneWidget);
      expect(
        find.text('It costs 1000 snowflakes. You\'ll have 150 left.'),
        findsOneWidget,
      );

      // "Not yet" spends nothing.
      await tester.tap(find.bySemanticsLabel('Not yet'));
      await tester.pumpAndSettle();
      expect(await store.spent(), 0);

      await tester.tap(
        find.bySemanticsLabel('Buy Northern Lights for 1000 snowflakes'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Yes!'));
      await tester.pumpAndSettle();
      expect(await store.spent(), 1000);
      expect(ActiveTheme.current.value, northernLightsTheme);
      expect(find.bySemanticsLabel('150 snowflakes'), findsOneWidget);

      // Switching back to the classic theme.
      await tester.tap(find.bySemanticsLabel('Use'));
      await tester.pumpAndSettle();
      expect(ActiveTheme.current.value, classicTheme);
    });
  });

  testWidgets('the start screen shows the snowflakes to spend', (tester) async {
    SharedPreferences.setMockInitialValues({
      DeviceSnowflakeBank.key: 730,
      DeviceThemeStore.spentKey: 500,
    });
    await tester.pumpWidget(
      const MaterialApp(home: StartScreen(animate: false)),
    );
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel('Shop. 230 snowflakes to spend'),
      findsOneWidget,
    );
  });
}
