import 'package:material_ui/material_ui.dart';

import '../game/debug_tweaks.dart';
import '../game/theme.dart';

/// Opens the debug panel: a sheet that slides up from the bottom with
/// settings you can change while play-testing (see [DebugTweaks]).
Future<void> showDebugPanel(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    // Lets the sheet grow taller than half the screen if it needs to.
    isScrollControlled: true,
    backgroundColor: Palette.snowHighlight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const DebugPanel(),
  );
}

/// The debug panel's contents. Only reachable in debug builds.
class DebugPanel extends StatelessWidget {
  const DebugPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bug_report_rounded, color: Palette.ink),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Debug panel',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Palette.ink,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: DebugTweaks.reset,
                  child: const Text('Reset'),
                ),
              ],
            ),
            const Text(
              'Changes apply to the next run and last until the app closes.',
              style: TextStyle(color: Palette.ink),
            ),
            const SizedBox(height: 16),
            _Stepper(
              label: 'Words per course',
              value: DebugTweaks.wordsPerCourse,
              min: DebugTweaks.minWords,
              max: DebugTweaks.maxWords,
            ),
            _Stepper(
              label: 'Word stays after a right answer',
              value: DebugTweaks.wordHoldCorrectTenths,
              min: 5,
              max: 50,
              step: 5,
              format: (tenths) => '${(tenths / 10).toStringAsFixed(1)}s',
            ),
            _Stepper(
              label: 'Word stays after a wrong answer',
              value: DebugTweaks.wordHoldWrongTenths,
              min: 10,
              max: 60,
              step: 5,
              format: (tenths) => '${(tenths / 10).toStringAsFixed(1)}s',
            ),
            _Stepper(
              label: 'Camera pan at the jump (% of screen)',
              value: DebugTweaks.cameraPanPercent,
              min: 0,
              max: 30,
              step: 2,
            ),
            _Stepper(
              label: 'Landings revealed from (% of air time)',
              value: DebugTweaks.landingRevealStart,
              min: 0,
              max: 60,
              step: 5,
            ),
            _Stepper(
              label: 'Reveal takes (% of air time)',
              value: DebugTweaks.landingRevealLength,
              min: 10,
              max: 80,
              step: 5,
            ),
            _Stepper(
              label: 'Speed-up by the finish (%)',
              value: DebugTweaks.endSpeedUp,
              min: 0,
              max: 80,
              step: 5,
            ),
            _Stepper(
              label: 'Speed limit at the start',
              value: DebugTweaks.speedLimitStartTenths,
              min: 10,
              max: 20,
              format: _times,
            ),
            _Stepper(
              label: 'Top speed by the finish',
              value: DebugTweaks.topSpeedTenths,
              min: 15,
              max: 35,
              format: _times,
            ),
            _Stepper(
              label: 'Speed per snowflake (thousandths)',
              value: DebugTweaks.snowflakeSpeedUpThousandths,
              min: 0,
              max: 20,
            ),
            _Stepper(
              label: 'Speed lost per hit (hundredths)',
              value: DebugTweaks.hitSpeedLossHundredths,
              min: 0,
              max: 20,
            ),
            const SizedBox(height: 12),
            const Text(
              'Snowflakes',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Palette.skyDeep,
              ),
            ),
            _Stepper(
              label: 'How often (0 = none)',
              value: DebugTweaks.snowflakeFrequency,
              min: 0,
              max: 10,
            ),
            _Stepper(
              label: 'Line length',
              value: DebugTweaks.snowflakeLineLength,
              min: 2,
              max: 10,
            ),
            _Stepper(
              label: 'Pickup radius (% of a lane)',
              value: DebugTweaks.snowflakePickupRadius,
              min: 20,
              max: 100,
              step: 5,
            ),
            const SizedBox(height: 12),
            const Text(
              'Obstacles',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: Palette.skyDeep,
              ),
            ),
            _Stepper(
              label: 'How many (0 = none)',
              value: DebugTweaks.obstacleDensity,
              min: 0,
              max: 10,
            ),
            _Stepper(
              label: 'How busy by the finish',
              value: DebugTweaks.obstacleEndTenths,
              min: 10,
              max: 40,
              step: 2,
              format: (tenths) => '${(tenths / 10).toStringAsFixed(1)}×',
            ),
            _Stepper(
              label: 'Closest rows by the finish (start: 0.40)',
              value: DebugTweaks.obstacleEndGapHundredths,
              min: 10,
              max: 40,
              step: 5,
              format: (h) => (h / 100).toStringAsFixed(2),
            ),
            _Stepper(
              label: 'Hitbox (% of the picture)',
              value: DebugTweaks.obstacleHitbox,
              min: 40,
              max: 100,
              step: 5,
            ),
            _Stepper(
              label: 'Slow-down after a hit (%)',
              value: DebugTweaks.obstacleSlowdown,
              min: 0,
              max: 80,
              step: 5,
            ),
            _Stepper(
              label: 'Snowflakes lost (% of the run\'s)',
              value: DebugTweaks.snowflakeLossPercent,
              min: 0,
              max: 50,
              step: 5,
            ),
            _Stepper(
              label: 'Can\'t be hit again for',
              value: DebugTweaks.invincibleTenths,
              min: 0,
              max: 30,
              step: 5,
              format: (tenths) => '${(tenths / 10).toStringAsFixed(1)}s',
            ),
          ],
        ),
      ),
    );
  }
}

/// A row with a label, a number and − / + buttons to change it.
/// Tenths shown as a speed: 25 → "2.5×".
String _times(int tenths) => '${(tenths / 10).toStringAsFixed(1)}×';

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.step = 1,
    this.format,
  });

  final String label;
  final ValueNotifier<int> value;
  final int min, max;

  /// How much each tap of − or + changes the value.
  final int step;

  /// How to show the value (left out: just the number).
  final String Function(int value)? format;

  /// Changes the live value (not the number shown when last drawn, so
  /// quick taps all count), never going past [min] or [max].
  void _change(int by) => value.value = (value.value + by).clamp(min, max);

  @override
  Widget build(BuildContext context) {
    // Redraws whenever the value changes.
    return ValueListenableBuilder<int>(
      valueListenable: value,
      builder: (context, current, _) => Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Palette.ink,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Fewer',
            onPressed: current > min ? () => _change(-step) : null,
            icon: const Icon(Icons.remove_rounded),
          ),
          SizedBox(
            width: 56,
            child: Text(
              format?.call(current) ?? '$current',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: Palette.ink,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'More',
            onPressed: current < max ? () => _change(step) : null,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
