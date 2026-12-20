import 'dart:ui' show Color, Size;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/theme.dart';
import 'snowflake_bank.dart';

/// The colours the slope is painted in: snow, trees, rocks, cabins, and
/// the glow along the far horizon. Each theme has its own set.
class SceneColors {
  const SceneColors({
    required this.sky,
    required this.skyLight,
    required this.horizon,
    required this.glowTop,
    required this.glowFade,
    required this.snowHighlight,
    required this.snow,
    required this.snowShade,
    required this.snowShadow,
    required this.pineLight,
    required this.pine,
    required this.pineDark,
    required this.trunk,
    required this.rock,
    required this.rockDark,
    required this.wood,
    required this.woodDark,
    this.glowShimmer = false,
  });

  /// The sky above the crest while the mist lifts at the start.
  final Color sky, skyLight, horizon;

  /// The glow along the top of the slope (the far horizon): [glowTop] at
  /// the very top, fading through [glowFade] to nothing.
  final Color glowTop, glowFade;

  /// True: the horizon glow slowly ripples, like the northern lights.
  final bool glowShimmer;

  final Color snowHighlight, snow, snowShade, snowShadow;
  final Color pineLight, pine, pineDark, trunk;
  final Color rock, rockDark, wood, woodDark;
}

/// A start screen picture: its size in pixels, how far down it the hill
/// top is (0 = top, 1 = bottom, measured in the middle, just below the
/// hill's outline), and how quickly the dome falls away (see
/// StartLayout.hillDrop). Measure new pictures the same way.
class BackgroundArt {
  const BackgroundArt(this.path, this.size, this.crest, this.dome);

  final String path;
  final Size size;
  final double crest, dome;

  static const classic = BackgroundArt(
    'assets/Homepage/title/Background.png',
    Size(852, 1846),
    0.66,
    0.29,
  );
}

/// A look for the game, bought with snowflakes in the Shop: the start
/// screen's picture and the slope's colours.
class GameTheme {
  const GameTheme({
    required this.id,
    required this.name,
    required this.price,
    required this.art,
    required this.blurb,
    required this.colors,
    this.ownObstacles = false,
    this.ownScenery = false,
  });

  final String id;
  final String name;

  /// What it costs in snowflakes (0: free, owned from the start).
  final int price;

  /// The start screen's picture, and where its hill is, so the skier
  /// stands on it.
  final BackgroundArt art;
  String get background => art.path;

  /// A line for the Shop card.
  final String blurb;

  final SceneColors colors;

  /// True when it has its own obstacles (an igloo instead of the
  /// snowman...): assets/characters/Obstacles/themes/`<id>_sheet.png`.
  final bool ownObstacles;

  /// True when it has its own pictures for the trees, bushes, rocks,
  /// snowman or cabin beside the run: assets/scenery/`<id>_sheet.png`.
  /// Anything without a picture there is drawn in code.
  final bool ownScenery;

  bool get free => price == 0;
}

/// The classic sunny day.
const classicTheme = GameTheme(
  id: 'classic',
  ownScenery: true,
  name: 'Sunny Slopes',
  price: 0,
  art: BackgroundArt.classic,
  blurb: 'Blue skies and fresh snow.',
  colors: SceneColors(
    sky: Palette.sky,
    skyLight: Palette.skyLight,
    horizon: Palette.sunsetPeach,
    glowTop: Color(0x66FF8FB8), // Sunset pink.
    glowFade: Color(0x1FCDB4F6), // Lilac.
    snowHighlight: Palette.snowHighlight,
    snow: Palette.snow,
    snowShade: Palette.snowShade,
    snowShadow: Palette.snowShadow,
    pineLight: Palette.pineLight,
    pine: Palette.pine,
    pineDark: Palette.pineDark,
    trunk: Palette.trunk,
    rock: Palette.rock,
    rockDark: Palette.rockDark,
    wood: Palette.wood,
    woodDark: Palette.woodDark,
  ),
);

/// Night skiing under the moon and the northern lights.
const northernLightsTheme = GameTheme(
  id: 'northern_lights',
  ownObstacles: true,
  ownScenery: true,
  name: 'Northern Lights',
  price: 1000,
  art: BackgroundArt(
    'assets/Homepage/title/northern_lights_background.png',
    Size(852, 1846),
    0.66,
    0.29,
  ),
  blurb: 'Ski under the moon and the glowing sky.',
  colors: SceneColors(
    sky: Color(0xFF1B2466),
    skyLight: Color(0xFF3A3C98),
    horizon: Color(0xFF4FD8A4), // Aurora green.
    glowTop: Color(0xB355F0B0), // Aurora green.
    glowFade: Color(0x59B07CFF), // Violet.
    glowShimmer: true,
    snowHighlight: Color(0xFFC6D2F2),
    snow: Color(0xFF8391CC),
    snowShade: Color(0xFF6773B3),
    snowShadow: Color(0xFF4D5394),
    pineLight: Color(0xFF3E9C8B),
    pine: Color(0xFF2A7D71),
    pineDark: Color(0xFF1A5755),
    trunk: Color(0xFF6E4630),
    rock: Color(0xFF6F6BA6),
    rockDark: Color(0xFF4F4B85),
    wood: Color(0xFF94603F),
    woodDark: Color(0xFF734530),
  ),
);

/// A candy-cane Christmas village at sunset.
const candylandTheme = GameTheme(
  id: 'candyland',
  ownObstacles: true,
  ownScenery: true,
  name: 'Candy Cane Christmas',
  price: 2000,
  art: BackgroundArt(
    'assets/Homepage/title/candyland_background.png',
    Size(852, 1846),
    0.687,
    0.27,
  ),
  blurb: 'Gingerbread, presents and peppermint snow.',
  colors: SceneColors(
    sky: Color(0xFFFF5FA8),
    skyLight: Color(0xFFFFA6C9),
    horizon: Color(0xFFFFC27A),
    glowTop: Color(0x80FFB347), // Warm gold.
    glowFade: Color(0x33FF7EB6), // Pink.
    snowHighlight: Color(0xFFFFFFFF),
    snow: Color(0xFFFFF0F6),
    snowShade: Color(0xFFF9DCEB),
    snowShadow: Color(0xFFE9B9D6),
    pineLight: Color(0xFF6FE0B0),
    pine: Color(0xFF3FC48F),
    pineDark: Color(0xFF24996C),
    trunk: Color(0xFFB0603F),
    rock: Color(0xFFC9A0C8),
    rockDark: Color(0xFFA77BA8),
    wood: Color(0xFFD9895A),
    woodDark: Color(0xFFA8613A),
  ),
);

/// A frozen valley with volcanoes and friendly dinosaurs.
const dinosaurTheme = GameTheme(
  id: 'dinosaur',
  ownObstacles: true,
  ownScenery: true,
  name: 'Ice Age Dinos',
  price: 3000,
  art: BackgroundArt(
    'assets/Homepage/title/dinosaur_background.png',
    Size(941, 2012),
    0.6335,
    0.25, // The source measured 0.30; the added sky makes it taller.
  ),
  blurb: 'Volcanoes, mammoths and baby dinosaurs.',
  colors: SceneColors(
    sky: Color(0xFF3FA9F5),
    skyLight: Color(0xFFA8DDF7),
    horizon: Color(0xFFFFB35C),
    glowTop: Color(0x80FF9F43), // Volcano orange.
    glowFade: Color(0x26FFD23F), // Gold.
    snowHighlight: Color(0xFFFFFFFF),
    snow: Color(0xFFEAF8F8),
    snowShade: Color(0xFFCDEDEE),
    snowShadow: Color(0xFFA9D6DC),
    pineLight: Color(0xFF7FD36A),
    pine: Color(0xFF4FB34A),
    pineDark: Color(0xFF2F8A3A),
    trunk: Color(0xFF8A5A3A),
    rock: Color(0xFF9C9488),
    rockDark: Color(0xFF756D63),
    wood: Color(0xFFB47A4C),
    woodDark: Color(0xFF865434),
  ),
);

/// Every theme, in Shop order (cheapest first).
const List<GameTheme> allThemes = [
  classicTheme,
  northernLightsTheme,
  candylandTheme,
  dinosaurTheme,
];

GameTheme themeById(String id) =>
    allThemes.firstWhere((t) => t.id == id, orElse: () => classicTheme);

/// The theme in use, for drawing. Set from [ThemeStore.selected] when the
/// app starts and whenever one is picked in the Shop.
abstract final class ActiveTheme {
  static final ValueNotifier<GameTheme> current = ValueNotifier(classicTheme);
}

/// The slope's colours for the theme in use. The game's drawing reads
/// these instead of [Palette]'s fixed ones for snow, trees, rocks and
/// cabins, so a theme recolours the slope. (The word sign, letters,
/// snowflakes and buttons keep [Palette]'s colours, so spelling always
/// looks the same.)
abstract final class Scene {
  static SceneColors get _c => ActiveTheme.current.value.colors;

  static Color get sky => _c.sky;
  static Color get skyLight => _c.skyLight;
  static Color get horizon => _c.horizon;
  static Color get glowTop => _c.glowTop;
  static Color get glowFade => _c.glowFade;
  static bool get glowShimmer => _c.glowShimmer;
  static Color get snowHighlight => _c.snowHighlight;
  static Color get snow => _c.snow;
  static Color get snowShade => _c.snowShade;
  static Color get snowShadow => _c.snowShadow;
  static Color get pineLight => _c.pineLight;
  static Color get pine => _c.pine;
  static Color get pineDark => _c.pineDark;
  static Color get trunk => _c.trunk;
  static Color get rock => _c.rock;
  static Color get rockDark => _c.rockDark;
  static Color get wood => _c.wood;
  static Color get woodDark => _c.woodDark;
}

/// What happened when trying to buy a theme.
enum BuyResult { bought, alreadyOwned, notEnough }

/// The themes bought, the one in use, and the snowflakes spent.
///
/// Snowflakes to spend are the lifetime total (see SnowflakeBank) minus
/// what's been spent, so spending never lowers the lifetime total (or the
/// Snowflake Collector badge, which counts it).
abstract interface class ThemeStore {
  Future<Set<String>> owned();
  Future<String> selected();
  Future<int> spent();

  /// Remembers [id] as bought, adding [price] to the snowflakes spent.
  Future<void> recordPurchase(String id, int price);

  Future<void> select(String id);
}

class DeviceThemeStore implements ThemeStore {
  static const String ownedKey = 'themes_owned_v1';
  static const String selectedKey = 'theme_selected_v1';
  static const String spentKey = 'snowflakes_spent_v1';

  @override
  Future<Set<String>> owned() async {
    final prefs = await SharedPreferences.getInstance();
    return {...?prefs.getStringList(ownedKey)};
  }

  @override
  Future<String> selected() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(selectedKey) ?? classicTheme.id;
  }

  @override
  Future<int> spent() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(spentKey) ?? 0;
  }

  @override
  Future<void> recordPurchase(String id, int price) async {
    final prefs = await SharedPreferences.getInstance();
    final owned = {...?prefs.getStringList(ownedKey), id};
    await prefs.setStringList(ownedKey, owned.toList()..sort());
    await prefs.setInt(spentKey, (prefs.getInt(spentKey) ?? 0) + price);
  }

  @override
  Future<void> select(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(selectedKey, id);
  }
}

/// Keeps everything in memory. Handy for tests.
class MemoryThemeStore implements ThemeStore {
  MemoryThemeStore({Set<String>? owned, this._selected = 'classic'})
    : _owned = {...?owned};

  final Set<String> _owned;
  String _selected;
  int _spent = 0;

  @override
  Future<Set<String>> owned() async => {..._owned};

  @override
  Future<String> selected() async => _selected;

  @override
  Future<int> spent() async => _spent;

  @override
  Future<void> recordPurchase(String id, int price) async {
    _owned.add(id);
    _spent += price;
  }

  @override
  Future<void> select(String id) async => _selected = id;
}

/// The Shop's rules: what's owned, what can be afforded, buying and
/// picking.
abstract final class ThemeShop {
  /// True when [theme] is free or has been bought.
  static bool owns(Set<String> owned, GameTheme theme) =>
      theme.free || owned.contains(theme.id);

  /// Snowflakes there are to spend.
  static int balance({required int lifetime, required int spent}) =>
      lifetime - spent < 0 ? 0 : lifetime - spent;

  /// Buys [theme] if there are enough snowflakes, and starts using it.
  static Future<BuyResult> buy(
    ThemeStore store,
    GameTheme theme, {
    required int lifetime,
  }) async {
    final owned = await store.owned();
    if (owns(owned, theme)) return BuyResult.alreadyOwned;
    final left = balance(lifetime: lifetime, spent: await store.spent());
    if (left < theme.price) return BuyResult.notEnough;
    await store.recordPurchase(theme.id, theme.price);
    snowflakesChanged.value++;
    await use(store, theme);
    return BuyResult.bought;
  }

  /// Starts using [theme] (if it's owned) and saves the choice.
  static Future<bool> use(ThemeStore store, GameTheme theme) async {
    if (!owns(await store.owned(), theme)) return false;
    await store.select(theme.id);
    ActiveTheme.current.value = theme;
    return true;
  }

  /// Puts the saved theme in use (once, when the app starts). A theme
  /// that isn't owned (or no longer exists) falls back to the classic one.
  static Future<void> load(ThemeStore store) async {
    final theme = themeById(await store.selected());
    ActiveTheme.current.value = owns(await store.owned(), theme)
        ? theme
        : classicTheme;
  }
}
