import 'package:material_ui/material_ui.dart';

import '../../game/theme.dart';
import '../../logic/high_scores.dart';
import '../../services/sound_effects.dart';
import 'storybook.dart';

/// "Enter your initials!": three big letter boxes (fill 1, 2 or all 3)
/// and an A–Z keypad, like
/// an arcade high score table. Shown on the results when a run makes the
/// board. Starts with the last initials used (if any), so a returning
/// player can just tap Save.
class InitialsEntry extends StatefulWidget {
  const InitialsEntry({
    super.key,
    required this.place,
    required this.onSave,
    required this.onSkip,
    this.start = '',
  });

  /// The run's place on its board (1 = best).
  final int place;

  /// Filled in to begin with.
  final String start;
  final ValueChanged<String> onSave;
  final VoidCallback onSkip;

  @override
  State<InitialsEntry> createState() => _InitialsEntryState();
}

class _InitialsEntryState extends State<InitialsEntry>
    with SingleTickerProviderStateMixin {
  late String _letters = Initials.clean(widget.start);

  /// The box the next letter goes in.
  late int _slot = _letters.length.clamp(0, Initials.length - 1);

  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  /// At least one letter in: ready to save.
  bool get _ready => _letters.isNotEmpty;
  bool get _blocked => _ready && !Initials.isAllowed(_letters);

  void _type(String letter) {
    MenuSounds.tap();
    setState(() {
      final chars = _letters.split('');
      if (_slot < chars.length) {
        chars[_slot] = letter;
      } else {
        chars.add(letter);
      }
      _letters = chars.join();
      if (_slot < Initials.length - 1) _slot++;
    });
  }

  void _back() {
    if (_letters.isEmpty) return;
    MenuSounds.tap();
    setState(() {
      // Clear the box picked, or the last letter if it's past the end.
      final at = _slot < _letters.length ? _slot : _letters.length - 1;
      _letters = _letters.substring(0, at);
      _slot = at;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Palette.ink.withValues(alpha: 0.7),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ScaleTransition(
              scale: CurvedAnimation(parent: _pop, curve: Curves.elasticOut),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Palette.skyLight, Palette.snowHighlight],
                    ),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: Palette.ink, width: 4),
                    boxShadow: const [
                      BoxShadow(color: Palette.ink, offset: Offset(0, 6)),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        child: OutlinedTitle(
                          widget.place == 1
                              ? 'NEW HIGH SCORE!'
                              : '#${widget.place} HIGH SCORE!',
                          fill: Palette.yellow,
                          fontSize: 34,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Enter your initials!',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Palette.ink,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < Initials.length; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: _box(i),
                            ),
                        ],
                      ),
                      SizedBox(
                        height: 26,
                        child: _blocked
                            ? const Center(
                                child: Text(
                                  'Try different letters!',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Palette.red,
                                  ),
                                ),
                              )
                            : null,
                      ),
                      _keypad(),
                      const SizedBox(height: 14),
                      Opacity(
                        opacity: _ready && !_blocked ? 1 : 0.4,
                        child: IgnorePointer(
                          ignoring: !_ready || _blocked,
                          child: ChunkyButton(
                            label: 'Save',
                            color: Palette.pine,
                            width: 200,
                            height: 62,
                            fontSize: 30,
                            onPressed: () => widget.onSave(_letters),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onSkip,
                        child: const Text(
                          'Skip',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Palette.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One letter box. The one the next letter goes in is gold.
  Widget _box(int i) {
    final letter = i < _letters.length ? _letters[i] : '';
    final picked = i == _slot;
    return Semantics(
      button: true,
      label: 'Letter ${i + 1}: ${letter.isEmpty ? 'empty' : letter}',
      excludeSemantics: true,
      child: GestureDetector(
        // Tap a box to change that letter (only up to the next empty one).
        onTap: () => setState(() => _slot = i.clamp(0, _letters.length)),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 72,
          height: 86,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: picked ? const Color(0xFFFFE07A) : Palette.snowHighlight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Palette.ink, width: picked ? 4 : 3),
            boxShadow: const [
              BoxShadow(color: Palette.ink, offset: Offset(0, 4)),
            ],
          ),
          child: letter.isEmpty
              ? Container(
                  width: 34,
                  height: 5,
                  margin: const EdgeInsets.only(top: 40),
                  decoration: BoxDecoration(
                    color: Palette.ink.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(3),
                  ),
                )
              : OutlinedTitle(letter, fill: Palette.orange, fontSize: 50),
        ),
      ),
    );
  }

  /// A to Z in rows of 7, with a back key at the end.
  Widget _keypad() {
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    final keys = <Widget>[
      for (final l in letters.split('')) _key(l, () => _type(l)),
      _key(
        '⌫',
        _back,
        icon: Icons.backspace_rounded,
        label: 'Delete',
        color: const Color(0xFFFFB3B3),
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        const across = 7;
        const gap = 6.0;
        final size = ((box.maxWidth - gap * (across - 1)) / across).clamp(
          30.0,
          52.0,
        );
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final k in keys) SizedBox.square(dimension: size, child: k),
          ],
        );
      },
    );
  }

  Widget _key(
    String text,
    VoidCallback onTap, {
    IconData? icon,
    String? label,
    Color color = Palette.snowHighlight,
  }) {
    return Semantics(
      button: true,
      label: label ?? text,
      excludeSemantics: true,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: Palette.ink, width: 2.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Center(
            child: icon != null
                ? Icon(icon, color: Palette.ink, size: 22)
                : FittedBox(
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        text,
                        style: const TextStyle(
                          fontFamily: 'Fredoka',
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: Palette.ink,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
