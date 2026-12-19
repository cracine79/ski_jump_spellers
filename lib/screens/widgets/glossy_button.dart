import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../services/sound_effects.dart';

// Glossy, chunky "3D" buttons in the style of the logo: a bright
// gradient face with a white shine across the top, a thick dark navy
// outline, and a darker edge underneath that the face pushes down onto
// when pressed.

/// The colours of the logo art, for the menu buttons and labels.
abstract final class LogoColors {
  /// The logo's dark navy outline.
  static const navy = Color(0xFF0B1A45);

  static const red = GlossColors(
    top: Color(0xFFFF6A3D),
    bottom: Color(0xFFE0283A),
    edge: Color(0xFF9E1B2C),
  );
  static const purple = GlossColors(
    top: Color(0xFFBB86FF),
    bottom: Color(0xFF7B4DDB),
    edge: Color(0xFF52309C),
  );
  static const blue = GlossColors(
    top: Color(0xFF55BDFF),
    bottom: Color(0xFF1E78E0),
    edge: Color(0xFF14529E),
  );
  static const green = GlossColors(
    top: Color(0xFF86E35E),
    bottom: Color(0xFF34B54A),
    edge: Color(0xFF217A33),
  );
  static const gold = GlossColors(
    top: Color(0xFFFFD84A),
    bottom: Color(0xFFF5A623),
    edge: Color(0xFFB36B12),
  );
  static const grey = GlossColors(
    top: Color(0xFFB9BED6),
    bottom: Color(0xFF8A90B0),
    edge: Color(0xFF5D6283),
  );
}

/// A button's colours: its face fades from [top] to [bottom], and its 3D
/// edge underneath is [edge].
class GlossColors {
  const GlossColors({
    required this.top,
    required this.bottom,
    required this.edge,
  });

  final Color top, bottom, edge;
}

/// Text in the rounded Fredoka font with an outline around it, like the
/// logo's letters.
class OutlinedLabel extends StatelessWidget {
  const OutlinedLabel(
    this.text, {
    super.key,
    required this.fontSize,
    this.fill = Colors.white,
    this.outline = LogoColors.navy,
    this.outlineWidth,
  });

  final String text;
  final double fontSize;
  final Color fill, outline;

  /// How thick the outline is. Left out, it's a fifth of [fontSize].
  final double? outlineWidth;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'Fredoka',
      fontWeight: FontWeight.w700,
      fontSize: fontSize,
      height: 1.1,
      letterSpacing: fontSize * 0.03,
    );
    return Stack(
      children: [
        // The outline: the same text drawn as a thick stroke, behind.
        ExcludeSemantics(
          child: Text(
            text,
            maxLines: 1,
            style: style.copyWith(
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = outlineWidth ?? fontSize / 5
                ..strokeJoin = StrokeJoin.round
                ..color = outline,
            ),
          ),
        ),
        Text(text, maxLines: 1, style: style.copyWith(color: fill)),
      ],
    );
  }
}

/// The big pill-shaped button (Play).
class GlossyPillButton extends StatelessWidget {
  const GlossyPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.colors = LogoColors.red,
    this.width = 260,
    this.height = 90,
  });

  final String label;
  final VoidCallback onPressed;
  final GlossColors colors;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    return _GlossyButton(
      semanticLabel: label,
      onPressed: onPressed,
      colors: colors,
      size: Size(width, height),
      round: false,
      child: OutlinedLabel(label, fontSize: height * 0.46),
    );
  }
}

/// A round button with an icon (Characters, Settings, Sound).
class GlossyRoundButton extends StatelessWidget {
  const GlossyRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.colors,
    this.size = 64,
  });

  final IconData icon;

  /// Read out by screen readers.
  final String label;
  final VoidCallback onPressed;
  final GlossColors colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    // A white icon with a navy outline: the icon drawn in navy a little
    // way off in 8 directions, behind the white one.
    final ring = size * 0.035;
    return _GlossyButton(
      semanticLabel: label,
      onPressed: onPressed,
      colors: colors,
      size: Size.square(size),
      round: true,
      child: Icon(
        icon,
        size: size * 0.5,
        color: Colors.white,
        shadows: [
          for (var i = 0; i < 8; i++)
            Shadow(
              color: LogoColors.navy,
              offset: Offset.fromDirection(i * pi / 4, ring),
            ),
        ],
      ),
    );
  }
}

/// The shared button: draws the edge and the face, and does the press.
///
/// Pressing pushes the face down onto its edge with a little squash.
/// Letting go plays a soft "boop" and springs it back up with a bounce.
class _GlossyButton extends StatefulWidget {
  const _GlossyButton({
    required this.semanticLabel,
    required this.onPressed,
    required this.colors,
    required this.size,
    required this.round,
    required this.child,
  });

  final String semanticLabel;
  final VoidCallback onPressed;
  final GlossColors colors;

  /// The face's size (the edge adds a little height below).
  final Size size;
  final bool round;
  final Widget child;

  @override
  State<_GlossyButton> createState() => _GlossyButtonState();
}

class _GlossyButtonState extends State<_GlossyButton> {
  bool _down = false;

  void _press(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final face = widget.size;
    // How tall the 3D edge under the face is.
    final depth = max(5.0, face.height * 0.1);
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTapDown: (_) => _press(true),
          onTapCancel: () => _press(false),
          onTapUp: (_) {
            _press(false);
            MenuSounds.tap();
            widget.onPressed();
          },
          child: AnimatedScale(
            // A little squash while held down.
            scale: _down ? 0.96 : 1,
            duration: Duration(milliseconds: _down ? 60 : 420),
            curve: _down ? Curves.easeOut : Curves.elasticOut,
            child: SizedBox(
              width: face.width,
              height: face.height + depth,
              child: Stack(
                children: [
                  // The edge underneath, with a soft shadow on the snow.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: face.height,
                    child: CustomPaint(
                      painter: _EdgePainter(
                        widget.colors.edge,
                        round: widget.round,
                      ),
                    ),
                  ),
                  // The face: pushed down onto the edge while pressed,
                  // springing back up with a bounce.
                  AnimatedPositioned(
                    duration: Duration(milliseconds: _down ? 60 : 380),
                    curve: _down ? Curves.easeOut : Curves.elasticOut,
                    left: 0,
                    right: 0,
                    top: _down ? depth * 0.85 : 0,
                    height: face.height,
                    child: CustomPaint(
                      painter: _FacePainter(widget.colors, round: widget.round),
                      child: Center(child: widget.child),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The button's outline shape in a box.
RRect _shape(Size size, {required bool round}) => RRect.fromRectAndRadius(
  Offset.zero & size,
  Radius.circular(size.height / 2),
);

double _outlineWidth(Size size) => max(3.0, size.height * 0.055);

class _EdgePainter extends CustomPainter {
  _EdgePainter(this.color, {required this.round});

  final Color color;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(size, round: round);
    // A soft blurred shadow just below.
    canvas.drawRRect(
      shape.shift(Offset(0, size.height * 0.08)),
      Paint()
        ..color = LogoColors.navy.withValues(alpha: 0.28)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * 0.08),
    );
    canvas.drawRRect(shape, Paint()..color = color);
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _outlineWidth(size)
        ..color = LogoColors.navy,
    );
  }

  @override
  bool shouldRepaint(_EdgePainter old) => old.color != color;
}

class _FacePainter extends CustomPainter {
  _FacePainter(this.colors, {required this.round});

  final GlossColors colors;
  final bool round;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = _shape(size, round: round);
    final h = size.height;

    // The face: bright at the top, deeper at the bottom.
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colors.top, colors.bottom],
        ).createShader(Offset.zero & size),
    );

    // The glossy shine across the top third.
    final inset = round ? size.width * 0.2 : h * 0.28;
    final shine = RRect.fromRectAndRadius(
      Rect.fromLTRB(inset, h * 0.09, size.width - inset, h * 0.4),
      Radius.circular(h * 0.18),
    );
    canvas.drawRRect(
      shine,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.75),
            Colors.white.withValues(alpha: 0.12),
          ],
        ).createShader(shine.outerRect),
    );

    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _outlineWidth(size)
        ..color = LogoColors.navy,
    );
  }

  @override
  bool shouldRepaint(_FacePainter old) =>
      old.colors != colors || old.round != round;
}
