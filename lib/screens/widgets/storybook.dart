import 'package:material_ui/material_ui.dart';

import '../../game/theme.dart';

// Storybook-style widgets shared by the menus and the game screen.

/// Big storybook-style text: a coloured fill with a thick ink outline.
class OutlinedTitle extends StatelessWidget {
  const OutlinedTitle(
    this.text, {
    super.key,
    required this.fill,
    this.fontSize = 58,
  });

  final String text;
  final Color fill;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: fontSize,
      height: 1.05,
      fontWeight: FontWeight.w900,
      letterSpacing: 1,
    );
    // Two copies of the text stacked: a thick outline behind, the fill on top.
    return Stack(
      children: [
        Text(
          text,
          style: style.copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = fontSize / 5.8
              ..strokeJoin = StrokeJoin.round
              ..color = Palette.ink,
          ),
        ),
        Text(text, style: style.copyWith(color: fill)),
      ],
    );
  }
}

/// A big, chunky button that looks like a sticker: thick outline, solid
/// shadow underneath, and it presses down when tapped.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = Palette.red,
    this.width = 260,
    this.height = 90,
    this.fontSize = 40,
  });

  final String label;
  final VoidCallback onPressed;
  final Color color;

  /// Size of the button face, and of its label.
  final double width, height, fontSize;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  static const _depth = 7.0;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onPressed();
        },
        child: SizedBox(
          width: widget.width,
          height: widget.height + _depth,
          child: Stack(
            children: [
              // Solid shadow.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: widget.height,
                child: _pill(Palette.ink),
              ),
              // The button face, which moves down when pressed.
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                left: 0,
                right: 0,
                top: _pressed ? _depth : 0,
                height: widget.height,
                child: _pill(
                  widget.color,
                  child: Text(
                    widget.label,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w900,
                      color: Palette.snowHighlight,
                      letterSpacing: 1,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(Color color, {Widget? child}) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(widget.height / 2),
        border: Border.all(color: Palette.ink, width: 4),
      ),
      child: child,
    );
  }
}

/// A big round button with an icon, in the same sticker style as
/// [ChunkyButton]: thick outline, solid shadow, presses down when tapped.
class RoundChunkyButton extends StatefulWidget {
  const RoundChunkyButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = 76,
    this.color = Palette.sky,
  });

  final IconData icon;

  /// Read out by screen readers.
  final String label;
  final VoidCallback onPressed;
  final double size;
  final Color color;

  @override
  State<RoundChunkyButton> createState() => _RoundChunkyButtonState();
}

class _RoundChunkyButtonState extends State<RoundChunkyButton> {
  static const _depth = 6.0;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onPressed();
        },
        child: SizedBox(
          width: size,
          height: size + _depth,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: size,
                child: _circle(Palette.ink),
              ),
              AnimatedPositioned(
                duration: const Duration(milliseconds: 70),
                left: 0,
                right: 0,
                top: _pressed ? _depth : 0,
                height: size,
                child: _circle(
                  widget.color,
                  child: Icon(
                    widget.icon,
                    size: size * 0.52,
                    color: Palette.snowHighlight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _circle(Color color, {Widget? child}) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Palette.ink, width: 4),
      ),
      child: child,
    );
  }
}
