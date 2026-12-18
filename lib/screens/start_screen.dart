import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';

import '../game/theme.dart';
import '../logic/app_settings.dart';
import 'characters_screen.dart';
import 'debug_panel.dart';
import 'game_screen.dart';
import 'settings_screen.dart';
import 'start_layout.dart';
import 'widgets/start_widgets.dart';
import 'widgets/glossy_button.dart';

/// The first screen: the snowy mountain picture with light falling snow,
/// the logo at the top, the skier on the hill in the middle, and the Play,
/// Characters, Settings and sound buttons at the bottom.
///
/// Everything is placed using [StartLayout], which knows where the hill
/// is in the background picture, so the skier stands exactly on it.
class StartScreen extends StatelessWidget {
  /// [animate] is turned off in tests (see start_widgets.dart).
  const StartScreen({super.key, this.animate = true});

  final bool animate;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          final layout = StartLayout(box.biggest, padding);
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
                  StartLayout.background,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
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
                  child: LogoTitle(width: layout.logoWidth, animate: animate),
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
                    width: (w * 0.84).clamp(0.0, small * 7),
                    // Redrawn when sound is turned on or off.
                    child: ValueListenableBuilder<bool>(
                      valueListenable: AppSettings.soundOn,
                      builder: (context, on, _) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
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
                            icon: Icons.settings_rounded,
                            label: 'Settings',
                            colors: LogoColors.blue,
                            size: small,
                            labelSize: labelSize,
                            onPressed: () =>
                                _open(context, const SettingsScreen()),
                          ),
                          _smallButton(
                            icon: on
                                ? Icons.volume_up_rounded
                                : Icons.volume_off_rounded,
                            label: on ? 'Sound on' : 'Sound off',
                            colors: on ? LogoColors.green : LogoColors.grey,
                            size: small,
                            labelSize: labelSize,
                            onPressed: () => AppSettings.setSoundOn(!on),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              Positioned.fill(child: Snowfall(animate: animate)),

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
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlossyRoundButton(
            icon: icon,
            label: label,
            colors: colors,
            size: size,
            onPressed: onPressed,
          ),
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
