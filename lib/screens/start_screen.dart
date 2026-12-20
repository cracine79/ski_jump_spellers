import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../logic/app_settings.dart';
import '../logic/snowflake_bank.dart';
import '../logic/themes.dart';
import 'characters_screen.dart';
import 'debug_panel.dart';
import 'game_screen.dart';
import 'settings_screen.dart';
import 'shop_screen.dart';
import 'start_layout.dart';
import 'trophies_screen.dart';
import 'word_picker_screen.dart';
import 'widgets/start_widgets.dart';
import 'widgets/glossy_button.dart';
import 'widgets/snowball_prank.dart';

/// The first screen: the snowy mountain picture with light falling snow,
/// the logo at the top, the skier on the hill in the middle, the Play
/// button, the Characters, Words, Trophies and Shop buttons, and the credits. Sound on/off and
/// Settings are small buttons in the top corners.
/// The Shop button shows the snowflakes there are to spend.
///
/// The background picture is the theme's (see [ActiveTheme]).
///
/// Everything is placed using [StartLayout], which knows where the hill
/// is in the background picture, so the skier stands exactly on it.
class StartScreen extends StatelessWidget {
  /// [animate] is turned off in tests (see start_widgets.dart).
  const StartScreen({super.key, this.animate = true});

  final bool animate;

  Future<void> _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      // Redrawn when a different theme is picked in the Shop. Left alone
      // for a minute, the skier throws a snowball at the screen.
      body: SnowballPrank(
        animate: animate,
        child: ValueListenableBuilder<GameTheme>(
          valueListenable: ActiveTheme.current,
          builder: (context, theme, _) => LayoutBuilder(
            builder: (context, box) {
              final layout = StartLayout(box.biggest, padding, art: theme.art);
              final w = layout.w;
              final playHeight = layout.playHeight;
              final small = layout.smallButtonSize;
              final labelSize = (small * 0.3).clamp(14.0, 22.0);
              final playWidth = playHeight * 2.9;
              // Where the buttons are, so the sparkles stay off them.
              final playArea = Rect.fromCenter(
                center: Offset(w / 2, layout.playCenterY),
                width: playWidth,
                height: playHeight * 1.2,
              );
              final rowArea = Rect.fromLTRB(
                0,
                layout.rowCenterY - small * 0.6,
                w,
                layout.rowCenterY + small * 0.6 + labelSize * 1.5,
              );
              // Room below the hill top for the skier's snow drift.
              final belowCrest = layout.skierHeight * 0.1;
              return Stack(
                children: [
                  // The background picture: sky, mountains and the hill.
                  Positioned(
                    left: (w - layout.backgroundWidth) / 2,
                    top: layout.backgroundTop,
                    width: layout.backgroundWidth,
                    height: layout.backgroundHeight,
                    child: Image.asset(
                      theme.background,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                      gaplessPlayback: true,
                    ),
                  ),
                  Positioned.fill(child: Snowfall(far: true, animate: animate)),
                  // Ski tracks and sparkles on the snow below the hill top.
                  Positioned.fill(
                    child: SnowLife(
                      crestY: layout.crestY,
                      avoid: [playArea, rowArea],
                      animate: animate,
                    ),
                  ),

                  // The logo, centred in the top quarter.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: layout.titleCenterY - layout.logoHeight / 2,
                    child: Center(
                      child: LogoTitle(
                        width: layout.logoWidth,
                        animate: animate,
                      ),
                    ),
                  ),

                  // The skier, with the bottom of the skis on the hill top.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: layout.crestY - layout.skierHeight * 1.05,
                    height: layout.skierHeight * 1.05 + belowCrest,
                    child: ValueListenableBuilder<String>(
                      // Redraws when a different character is picked.
                      valueListenable: AppSettings.characterId,
                      builder: (context, _, _) => IdleSkier(
                        character: AppSettings.character,
                        height: layout.skierHeight,
                        belowCrest: belowCrest,
                        hillDrop: layout.hillDrop,
                        animate: animate,
                      ),
                    ),
                  ),

                  // Play, below the hill.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: layout.playCenterY - playHeight / 2,
                    child: Center(
                      child: Pulse(
                        animate: animate,
                        child: GlossyPillButton(
                          label: 'PLAY',
                          width: playWidth,
                          height: playHeight,
                          onPressed: () => _open(context, const GameScreen()),
                        ),
                      ),
                    ),
                  ),

                  // The small buttons, evenly spaced across the middle.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: layout.rowCenterY - small / 2,
                    child: Center(
                      child: SizedBox(
                        width: (w * 0.84).clamp(0.0, small * 6.5),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          // Labels in a line, whatever each button's size.
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _smallButton(
                              icon: Icons.face_rounded,
                              label: 'Characters',
                              colors: LogoColors.purple,
                              size: small,
                              labelSize: labelSize,
                              onPressed: () =>
                                  _open(context, const CharactersScreen()),
                            ),
                            _smallButton(
                              icon: Icons.menu_book_rounded,
                              label: 'Words',
                              colors: LogoColors.green,
                              size: small,
                              labelSize: labelSize,
                              onPressed: () =>
                                  _open(context, const WordPickerScreen()),
                            ),
                            _smallButton(
                              icon: Icons.emoji_events_rounded,
                              label: 'Trophies',
                              colors: LogoColors.red,
                              size: small,
                              labelSize: labelSize,
                              onPressed: () =>
                                  _open(context, const TrophiesScreen()),
                            ),
                            _labelled(
                              label: 'Shop',
                              labelSize: labelSize,
                              button: ShopButton(
                                size: small,
                                onOpen: () =>
                                    _open(context, const ShopScreen()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // The credits, at the very bottom.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: layout.creditsBottom,
                    child: Semantics(
                      label: 'A game by CharLee Racine. Niuniu Studios.',
                      excludeSemantics: true,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final line in const [
                            'A Game by CharLee Racine',
                            'Niuniu Studios',
                          ])
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: OutlinedLabel(
                                line,
                                fontSize: layout.creditsSize,
                                fill: Colors.white,
                                outline: LogoColors.navy,
                                outlineWidth: layout.creditsSize * 0.25,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),

                  Positioned.fill(child: Snowfall(animate: animate)),
                  // The secret snowball: from the skier's raised hand to the
                  // middle of the screen.
                  Positioned.fill(
                    child: SnowballSplat(
                      from: Offset(
                        w / 2 - layout.skierHeight * 0.3,
                        layout.crestY - layout.skierHeight * 0.95,
                      ),
                      at: Offset(
                        w * 0.52,
                        layout.crestY - layout.skierHeight * 0.55,
                      ),
                      size: w * 0.22,
                    ),
                  ),

                  // Sound on/off, small in the top corner. Redrawn when sound
                  // effects or music are turned on or off.
                  Positioned(
                    top: padding.top + 8,
                    left: 12,
                    child: ListenableBuilder(
                      listenable: Listenable.merge([
                        AppSettings.soundOn,
                        AppSettings.musicOn,
                      ]),
                      builder: (context, _) {
                        final on = AppSettings.anySoundOn;
                        return GlossyRoundButton(
                          icon: on
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                          label: on ? 'Sound on' : 'Sound off',
                          colors: on ? LogoColors.green : LogoColors.grey,
                          size: (small * 0.72).clamp(40.0, 56.0),
                          onPressed: () => AppSettings.setAllSound(!on),
                        );
                      },
                    ),
                  ),

                  // Settings, small in the other top corner.
                  Positioned(
                    top: padding.top + 8,
                    right: 12,
                    child: GlossyRoundButton(
                      icon: Icons.settings_rounded,
                      label: 'Settings',
                      colors: LogoColors.blue,
                      size: (small * 0.72).clamp(40.0, 56.0),
                      onPressed: () => _open(context, const SettingsScreen()),
                    ),
                  ),

                  // The debug panel button: only when Debug mode is on in
                  // Settings, and only in debug builds (run from your
                  // computer), never in the version kids download.
                  if (kDebugMode)
                    Positioned(
                      top: padding.top + 4,
                      right: 8,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: AppSettings.debugMode,
                        builder: (context, on, _) => !on
                            ? const SizedBox.shrink()
                            : IconButton(
                                tooltip: 'Debug panel',
                                color: Palette.ink,
                                icon: const Icon(Icons.bug_report_rounded),
                                onPressed: () => showDebugPanel(context),
                              ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// A round button with its name written underneath.
  Widget _smallButton({
    required IconData icon,
    required String label,
    required GlossColors colors,
    required double size,
    required double labelSize,
    required VoidCallback onPressed,
  }) {
    return _labelled(
      label: label,
      labelSize: labelSize,
      button: GlossyRoundButton(
        icon: icon,
        label: label,
        colors: colors,
        size: size,
        onPressed: onPressed,
      ),
    );
  }

  /// [button] with [label] written underneath, taking its share of the
  /// row.
  Widget _labelled({
    required String label,
    required double labelSize,
    required Widget button,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          button,
          const SizedBox(height: 2),
          // Shrinks to fit its share of the row, if it ever has to (big
          // accessibility text, or a very narrow screen).
          ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              // Navy with a thin white outline, so it reads on the snow.
              child: OutlinedLabel(
                label,
                fontSize: labelSize,
                fill: LogoColors.navy,
                outline: Colors.white,
                outlineWidth: labelSize * 0.22,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The Shop button: a gold round button with a little navy badge showing
/// the snowflakes there are to spend. The count is read again whenever
/// snowflakes are earned or spent.
class ShopButton extends StatefulWidget {
  const ShopButton({
    super.key,
    required this.size,
    required this.onOpen,
    this.snowflakeBank,
    this.themeStore,
  });

  final double size;
  final VoidCallback onOpen;
  final SnowflakeBank? snowflakeBank;
  final ThemeStore? themeStore;

  @override
  State<ShopButton> createState() => _ShopButtonState();
}

class _ShopButtonState extends State<ShopButton> {
  int? _count;

  @override
  void initState() {
    super.initState();
    _load();
    snowflakesChanged.addListener(_load);
  }

  @override
  void dispose() {
    snowflakesChanged.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final lifetime = await (widget.snowflakeBank ?? DeviceSnowflakeBank())
        .total();
    final spent = await (widget.themeStore ?? DeviceThemeStore()).spent();
    if (mounted) {
      setState(
        () => _count = ThemeShop.balance(lifetime: lifetime, spent: spent),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final badge = size * 0.36;
    return Semantics(
      container: true,
      button: true,
      label: 'Shop. ${_count ?? 0} snowflakes to spend',
      excludeSemantics: true,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          GlossyRoundButton(
            icon: Icons.storefront_rounded,
            label: 'Shop',
            colors: LogoColors.gold,
            size: size,
            onPressed: widget.onOpen,
          ),
          // The snowflakes to spend, on a small navy badge at the top.
          if (_count != null)
            Positioned(
              top: -badge * 0.55,
              child: IgnorePointer(
                child: Container(
                  height: badge,
                  padding: EdgeInsets.symmetric(horizontal: badge * 0.3),
                  decoration: BoxDecoration(
                    color: LogoColors.navy,
                    borderRadius: BorderRadius.circular(badge / 2),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.ac_unit_rounded,
                        size: badge * 0.62,
                        color: const Color(0xFF7FD6FF),
                      ),
                      SizedBox(width: badge * 0.1),
                      Text(
                        '$_count',
                        style: TextStyle(
                          fontSize: badge * 0.62,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
