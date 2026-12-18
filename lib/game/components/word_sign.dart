import 'dart:math';
import 'dart:ui' hide TextStyle;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle;

import '../../logic/word_flow.dart';
import '../../models/spelling_word.dart';
import '../game_settings.dart';
import '../jump_director.dart';
import '../ski_game.dart';
import '../theme.dart';

/// A small rounded sign floating above the skier, showing the word with
/// one glowing blank where the missing letters go (e.g. "__ite"). The
/// blank is always the same width ([blankCells] letters), so it never
/// gives away how many letters are missing.
///
/// After a jump the chosen letters land in the blank, and the word
/// re-forms to fit them (smoothly widening or narrowing):
///  - right: the whole word turns green and sparkles
///  - wrong: the letters turn red and shake, then the right letters pop in
///
/// It only *reads* the [WordFlow]; it never changes it. It keeps its own
/// copy of the word it's showing ([shownWord]), taken when the gap first
/// appears (SHOW GAP), so even while it fades out it can never show a
/// different word, or a new word already filled in.
class WordSign extends Component with HasGameReference<SkiGame> {
  WordSign(this.flow) : super(priority: 15);

  final WordFlow flow;

  /// 0 = hidden, 1 = fully shown. Drives the pop-in.
  double _appear = 0;
  double _t = 0;

  /// 0 = full size, 1 = shrunk out of the way of the jump signs.
  double _shrink = 0;

  /// Seconds since [WordFlow.answer] last changed (for its animations).
  double _answerT = 0;
  Answer _lastAnswer = Answer.none;

  /// Where the middle of the gap is right now (world coordinates) and how
  /// big its letters are, so flying letters know where to go.
  Offset? gapCenter;

  /// The space the sign took up when last drawn (screen pixels), or null
  /// when hidden. Lets tests check nothing covers it.
  Rect? drawnRect;
  double gapFontSize = 30;

  /// Width of the empty blank, in letters.
  static const double blankCells = 2;

  /// Width of the gap right now, in letters. Eases towards the width of
  /// whatever is in it, so the word re-forms smoothly.
  double _gapCells = blankCells;

  final Map<String, TextPainter> _painters = {};
  double _paintersSize = 0;

  /// The word on the sign (null when there's nothing to show), and what's
  /// in its gap. Copied from the flow only while the flow is on that same
  /// word; frozen while fading out.
  SpellingWord? shownWord;
  Answer _answer = Answer.none;
  String? _guess;

  /// What the sign has in its gap right now (for tests).
  Answer get shownAnswer => _answer;
  String? get shownGuess => _guess;

  /// 1 = fully visible, 0 = gone. Fades out smoothly during CLEAR.
  double opacity = 0;

  /// The phases in which the sign is up.
  bool get _showing =>
      flow.phase == JumpPhase.showingWord ||
      flow.phase == JumpPhase.answered ||
      flow.phase == JumpPhase.result;

  @override
  void update(double dt) {
    super.update(dt);
    _t += dt;

    // SHOW GAP: take a fresh copy of the new word, with an empty blank.
    // Everything from the last word is reset here.
    final word = flow.word;
    if (flow.phase == JumpPhase.showingWord &&
        word != null &&
        !identical(word, shownWord)) {
      shownWord = word;
      _answer = Answer.none;
      _guess = null;
      _lastAnswer = Answer.none;
      _answerT = 0;
      _gapCells = blankCells;
      _appear = 0;
    }
    // Follow the answer only while the flow is still on our word.
    if (_showing && identical(word, shownWord)) {
      _answer = flow.answer;
      _guess = flow.guess;
    }

    if (_showing && shownWord != null) {
      opacity = 1;
      _appear = min(1, _appear + dt * 3); // Pop in over a third of a second.
    } else {
      // CLEAR (or anything else): fade out smoothly, then let go of the word.
      opacity = max(0, opacity - dt / GameSettings.wordFadeOut);
      if (opacity == 0) {
        shownWord = null;
        _appear = 0;
      }
    }

    if (_answer != _lastAnswer) {
      _lastAnswer = _answer;
      _answerT = 0;
    }
    _answerT += dt;

    final guess = _guess;
    final fitTo = switch (_answer) {
      Answer.none || Answer.flying => blankCells,
      _ =>
        guess == null || guess.isEmpty ? blankCells : guess.length.toDouble(),
    };
    _gapCells += (fitTo - _gapCells) * (1 - exp(-dt * 14));

    // Shrink as the jumps come close, so the bubble never gets in the way
    // of their signs; grow back once we've landed.
    final target = switch (game.jumps.stage) {
      JumpStage.approaching =>
        ((game.farDepth - game.roundDepth!) / (game.farDepth - 1.25)).clamp(
          0.0,
          1.0,
        ),
      JumpStage.onRamp || JumpStage.airborne => 1.0,
      _ => 0.0,
    };
    _shrink += (target - _shrink) * (1 - exp(-dt * 6));

    // In the air, rise above the tallest trick pose (eased, so it glides
    // up and back down rather than jumping).
    final skier = game.skier;
    final airborne = game.jumps.stage == JumpStage.airborne && skier.isPlaced;
    final raise = airborne ? max(0.0, _groundTop - skier.airborneTop) : 0.0;
    _raise += (raise - _raise) * (1 - exp(-dt * 12));
  }

  /// Extra height above the skier during a jump, in screen pixels.
  double _raise = 0;

  /// The top of the skier as the bubble normally sees it.
  double get _groundTop {
    final skier = game.skier;
    return skier.y - skier.size.y * skier.anchor.y - skier.airHeight;
  }

  double get _fontSize => (game.size.x * 0.075).clamp(26.0, 44.0);

  TextPainter _letter(String char, Color color, double fontSize) {
    if (fontSize != _paintersSize) {
      _painters.clear();
      _paintersSize = fontSize;
    }
    return _painters.putIfAbsent(
      '$char|${color.toARGB32()}',
      () => TextPainter(
        text: TextSpan(
          text: char,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  @override
  void render(Canvas canvas) {
    final word = shownWord;
    if (opacity <= 0 || word == null) {
      gapCenter = null;
      drawnRect = null;
      return;
    }

    final fontSize = _fontSize;
    final before = word.game.before, after = word.game.after;
    final answer = _answer;
    final guess = _guess;

    // Sizes: every letter gets the same width cell; the gap is
    // [_gapCells] cells wide.
    final cell = fontSize * 0.74;
    final gap = fontSize * 0.08;
    final gapW = _gapCells * cell + max(0.0, _gapCells - 1) * gap;
    final letters = before.length + after.length;
    final padX = fontSize * 0.45, padY = fontSize * 0.28;
    final rowW = letters * (cell + gap) + gapW;
    final boxH = fontSize * 1.12;
    final signW = rowW + padX * 2, signH = boxH + padY * 2;
    final tail = fontSize * 0.35;

    // Float just above the pom-pom, bobbing gently, kept on screen.
    final skier = game.skier;
    final bob = sin(_t * 2.4) * fontSize * 0.06;
    // Pop-in: grow from the tail's tip with a little overshoot.
    final pop = _easeOutBack(_appear) * (1 - 0.3 * _shrink);
    var bottom = _groundTop - _raise - fontSize * 0.25 + bob;
    // Risen above a trick, but never up into the counters at the top.
    if (_raise > 0) {
      final highest =
          game.viewTop + game.hudBottom + 6 + (tail + signH) * max(pop, 0);
      bottom = max(bottom, min(highest, _groundTop - fontSize * 0.25 + bob));
    }
    final margin = fontSize * 0.3;
    final cx = skier.x.clamp(
      signW / 2 + margin,
      game.size.x - signW / 2 - margin,
    );
    final panel = Rect.fromLTWH(
      cx - signW / 2,
      bottom - tail - signH,
      signW,
      signH,
    );

    final pivot = Offset(skier.x, bottom);

    // Where the gap sits on the sign.
    final left = panel.left + padX;
    final top = panel.top + padY;
    final gapRect = Rect.fromLTWH(
      left + before.length * (cell + gap),
      top,
      gapW,
      boxH,
    );

    // Tell the flying letters where the gap is.
    gapCenter = pivot + (gapRect.center - pivot) * pop;
    drawnRect = Rect.fromPoints(
      pivot + (panel.topLeft - pivot) * pop,
      pivot + (panel.bottomRight - pivot) * pop,
    ).shift(Offset(0, -game.viewTop));
    gapFontSize = fontSize * pop;

    // A wrong answer shakes, quickly settling.
    final shake = answer == Answer.wrong
        ? sin(_answerT * 45) * fontSize * 0.14 * max(0, 1 - _answerT / 0.6)
        : 0.0;

    canvas.save();
    if (opacity < 1) {
      // Fading out: draw everything onto a see-through layer.
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }
    canvas.translate(pivot.dx + shake, pivot.dy);
    canvas.scale(pop);
    canvas.translate(-pivot.dx, -pivot.dy);

    if (answer == Answer.correct) _paintGlow(canvas, panel, fontSize);
    _paintPanel(canvas, panel, skier.x, bottom, tail, fontSize);

    // The letters around the gap.
    final wordColor = answer == Answer.correct ? Palette.pineDark : Palette.ink;
    for (var i = 0; i < before.length; i++) {
      final slot = Rect.fromLTWH(left + i * (cell + gap), top, cell, boxH);
      _paintLetter(canvas, before[i], wordColor, slot, fontSize, 1);
    }
    for (var i = 0; i < after.length; i++) {
      final slot = Rect.fromLTWH(
        gapRect.right + gap + i * (cell + gap),
        top,
        cell,
        boxH,
      );
      _paintLetter(canvas, after[i], wordColor, slot, fontSize, 1);
    }

    // The gap: one blank, or the letters that landed in it.
    final shown = guess ?? '';
    Rect slotFor(int k) {
      final n = shown.length;
      final used = n * cell + max(0, n - 1) * gap;
      final x0 = gapRect.center.dx - used / 2;
      return Rect.fromLTWH(x0 + k * (cell + gap), top, cell, boxH);
    }

    final glow = 0.55 + 0.45 * sin(_t * 4); // The blank pulses softly.
    switch (answer) {
      case Answer.none || Answer.flying:
        _paintBlank(canvas, gapRect, fontSize, glow);
      case Answer.wrong:
        _paintBlank(canvas, gapRect, fontSize, 1, wrong: true);
        for (var k = 0; k < shown.length; k++) {
          _paintLetter(canvas, shown[k], Palette.red, slotFor(k), fontSize, 1);
        }
      case Answer.correct:
        for (var k = 0; k < shown.length; k++) {
          _paintLetter(
            canvas,
            shown[k],
            Palette.pineDark,
            slotFor(k),
            fontSize,
            _easeOutBack((_answerT / 0.3).clamp(0.0, 1.0)),
          );
        }
      case Answer.corrected:
        // The right letters pop in, one after another, on a soft green.
        _paintCorrectedBox(
          canvas,
          gapRect.deflate(fontSize * 0.04),
          fontSize,
          (_answerT / 0.3).clamp(0.0, 1.0),
        );
        for (var k = 0; k < shown.length; k++) {
          final p = ((_answerT - k * 0.12) / 0.3).clamp(0.0, 1.0);
          _paintLetter(
            canvas,
            shown[k],
            Palette.pineDark,
            slotFor(k),
            fontSize,
            _easeOutBack(p),
          );
        }
    }

    if (answer == Answer.correct) _paintSparkles(canvas, panel, fontSize);
    if (opacity < 1) canvas.restore(); // The see-through layer.
    canvas.restore();
  }

  void _paintLetter(
    Canvas canvas,
    String char,
    Color color,
    Rect slot,
    double fontSize,
    double scale,
  ) {
    if (scale <= 0) return;
    final letter = _letter(char, color, fontSize);
    canvas.save();
    canvas.translate(slot.center.dx, slot.center.dy);
    canvas.scale(scale);
    letter.paint(canvas, Offset(-letter.width / 2, -letter.height / 2));
    canvas.restore();
  }

  void _paintPanel(
    Canvas canvas,
    Rect panel,
    double tipX,
    double tipY,
    double tail,
    double fontSize,
  ) {
    final radius = Radius.circular(fontSize * 0.45);
    // The little pointer under the sign, aimed at the skier.
    final px = tipX.clamp(
      panel.left + fontSize * 0.6,
      panel.right - fontSize * 0.6,
    );
    final shape = Path()
      ..addRRect(RRect.fromRectAndRadius(panel, radius))
      ..addPath(
        GameStyle.roundedPolygon([
          Offset(px - tail, panel.bottom - 2),
          Offset(px + tail, panel.bottom - 2),
          Offset(px, tipY),
        ], 3),
        Offset.zero,
      );
    final sign = Path.combine(PathOperation.union, shape, Path());

    // Soft shadow, then the snowy-white sign with a thick ink outline.
    canvas.drawPath(
      sign.shift(Offset(0, fontSize * 0.12)),
      GameStyle.fill(Palette.ink.withValues(alpha: 0.18)),
    );
    GameStyle.shape(canvas, sign, Palette.snowHighlight);
  }

  /// A pulsing green halo behind the sign for a right answer.
  void _paintGlow(Canvas canvas, Rect panel, double fontSize) {
    final pulse = 0.6 + 0.4 * sin(_answerT * 10);
    final fadeIn = (_answerT / 0.15).clamp(0.0, 1.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        panel.inflate(fontSize * 0.25),
        Radius.circular(fontSize * 0.6),
      ),
      Paint()
        ..color = Palette.pineLight.withValues(alpha: 0.85 * pulse * fadeIn)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, fontSize * 0.35),
    );
  }

  /// Twinkly stars bursting out around the sign for a right answer.
  void _paintSparkles(Canvas canvas, Rect panel, double fontSize) {
    const count = 10;
    final life = (_answerT / 1.4).clamp(0.0, 1.0);
    if (life >= 1) return;
    for (var i = 0; i < count; i++) {
      // Spread evenly round the sign, each with its own twinkle.
      final a = i / count * pi * 2 + 0.3;
      final out = 0.55 + 0.45 * _easeOut(life);
      final at =
          panel.center +
          Offset(
            cos(a) * panel.width * 0.62 * out,
            sin(a) * panel.height * 0.9 * out,
          );
      final twinkle = 0.5 + 0.5 * sin(_answerT * 14 + i * 1.7);
      final r = fontSize * (0.16 + 0.12 * twinkle) * (1 - life * 0.6);
      _star(
        canvas,
        at,
        r,
        i.isEven ? Palette.yellow : Palette.snowHighlight,
        alpha: 1 - life * life,
      );
    }
  }

  void _star(
    Canvas canvas,
    Offset c,
    double r,
    Color color, {
    double alpha = 1,
  }) {
    final star = Path();
    for (var k = 0; k < 8; k++) {
      final rr = k.isEven ? r : r * 0.38;
      final a = k / 8 * pi * 2 - pi / 2;
      final p = c + Offset(cos(a) * rr, sin(a) * rr);
      k == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    star.close();
    canvas.drawPath(star, GameStyle.fill(color.withValues(alpha: alpha)));
    canvas.drawPath(
      star,
      GameStyle.stroke(color: Palette.ink.withValues(alpha: alpha), width: 1.5),
    );
  }

  /// The empty gap: a soft glowing patch with one thick blank line along
  /// the bottom, like "__" on a worksheet. Red after a wrong answer.
  void _paintBlank(
    Canvas canvas,
    Rect gap,
    double fontSize,
    double glow, {
    bool wrong = false,
  }) {
    final patch = RRect.fromRectAndRadius(
      gap.deflate(fontSize * 0.04),
      Radius.circular(fontSize * 0.18),
    );
    // A soft glow behind: sunny yellow, or red for a wrong answer.
    canvas.drawRRect(
      patch,
      Paint()
        ..color = (wrong ? Palette.red : Palette.yellow).withValues(
          alpha: 0.35 * glow + 0.12,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, fontSize * 0.2),
    );
    // The blank line itself, with a dark outline so it reads on white.
    final y = gap.bottom - fontSize * 0.14;
    final from = Offset(gap.left + fontSize * 0.06, y);
    final to = Offset(gap.right - fontSize * 0.06, y);
    final thick = max(4.0, fontSize * 0.13);
    canvas.drawLine(
      from,
      to,
      GameStyle.stroke(width: thick + GameStyle.outline * 2),
    );
    canvas.drawLine(
      from,
      to,
      GameStyle.stroke(
        color: wrong ? Palette.red : Palette.orange,
        width: thick,
      ),
    );
  }

  void _paintCorrectedBox(Canvas canvas, Rect box, double fontSize, double p) {
    if (p <= 0) return;
    final grow = _easeOutBack(p);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: box.center,
        width: box.width * grow,
        height: box.height * grow,
      ),
      Radius.circular(fontSize * 0.18),
    );
    canvas.drawRRect(rrect, GameStyle.fill(const Color(0xFFDDF7E8)));
    canvas.drawRRect(
      rrect,
      GameStyle.stroke(color: Palette.pine, width: max(2.5, fontSize * 0.09)),
    );
  }

  static double _easeOut(double t) => 1 - (1 - t) * (1 - t);

  /// Shoots slightly past 1, then settles: a springy pop.
  static double _easeOutBack(double t) {
    const c1 = 1.70158, c3 = c1 + 1;
    final u = t - 1;
    return 1 + c3 * u * u * u + c1 * u * u;
  }
}
