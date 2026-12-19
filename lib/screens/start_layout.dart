import 'package:material_ui/material_ui.dart' show EdgeInsets, Size;

import '../logic/themes.dart';

/// Where everything goes on the start screen, worked out from the screen
/// size and the background picture, so the skier stands exactly on the
/// picture's hill on any screen.
///
/// Top quarter: the logo. Middle: the skier on the hill. Bottom: the
/// Play button, the row of small buttons, and the credits.
class StartLayout {
  StartLayout(this.size, this.padding, {this.art = BackgroundArt.classic});

  /// The theme's background picture (see [GameTheme.art]).
  final BackgroundArt art;

  /// The whole screen, and the notch / home bar areas (safe area).
  final Size size;
  final EdgeInsets padding;

  double get w => size.width;
  double get h => size.height;

  /// The logo's size: as wide as fits the top quarter (it's 3 times as
  /// wide as it is tall), but no wider than most of the screen.
  double get logoWidth {
    final room = (h * 0.25 - padding.top - 8) * 3;
    final width = room < w * 0.88 ? room : w * 0.88;
    return width < 620 ? width : 620;
  }

  double get logoHeight => logoWidth / logoAspect;

  /// The logo picture's width divided by its height.
  static const double logoAspect = 1400 / 467;

  /// The middle of the logo.
  double get titleCenterY {
    final top = padding.top + 8;
    final bottom = h * 0.25;
    return (top + bottom) / 2;
  }

  /// The classic background picture, its size in pixels, and how far
  /// down it the top of the hill is (0 = top, 1 = bottom): the snow just
  /// below the hill's thick outline, measured in the middle of the
  /// picture. The hill is a dome, so away from the middle its top is
  /// lower: see [hillDrop]. Each Shop theme has its own (see [art]).
  static const background = 'assets/Homepage/title/Background.png';
  static const Size backgroundSize = Size(852, 1846);
  static const double backgroundCrest = 0.66;

  /// How quickly the dome falls away: measured on the picture, its top is
  /// lower by this times (distance from the middle)², all as fractions of
  /// the picture's width and height.
  static const double backgroundDome = 0.29;

  /// The classic picture's scale: big enough to cover the whole screen,
  /// keeping its shape. On a wider screen (an iPad) some of its top and
  /// bottom are cut off.
  double get _classicScale {
    final across = w / backgroundSize.width;
    final down = h / backgroundSize.height;
    return across > down ? across : down;
  }

  /// Where the classic picture's hill top lands. When some of it has to
  /// be cut off, it's moved so the hill top lands about 69% of the way
  /// down the screen, never leaving a gap at either edge. Every theme's
  /// hill top goes here too, so the buttons always fit below it.
  double get crestY {
    final height = backgroundSize.height * _classicScale;
    final wanted = h * 0.69 - backgroundCrest * height;
    final highest = h - height; // Bottom edge on the screen's.
    // (When the picture is exactly as tall as the screen, rounding can
    // put [highest] a hair above 0, and clamp() would throw.)
    final top = wanted.clamp(highest < 0 ? highest : 0.0, 0.0);
    return top + backgroundCrest * height;
  }

  /// The theme's picture's scale: covering the screen, with its hill top
  /// at [crestY]. A picture with less snow below its hill than the
  /// classic one is made bigger (cutting off some of its sides and sky).
  double get backgroundScale {
    final size = art.size;
    final cover = [
      w / size.width,
      h / size.height,
      (h - crestY) / ((1 - art.crest) * size.height), // Snow to the bottom.
      crestY / (art.crest * size.height), // Sky to the top.
    ];
    return cover.reduce((a, b) => a > b ? a : b);
  }

  double get backgroundHeight => art.size.height * backgroundScale;
  double get backgroundWidth => art.size.width * backgroundScale;

  /// Where the background's top edge goes (0 or above the screen).
  double get backgroundTop => crestY - art.crest * backgroundHeight;

  /// How much lower the hill top is [dx] pixels right (or left) of the
  /// middle of the screen.
  double hillDrop(double dx) {
    final across = dx / backgroundWidth;
    return art.dome * across * across * backgroundHeight;
  }

  /// The skier's height: about 37% of the screen (less on wide screens,
  /// so they don't get too big).
  double get skierHeight {
    final tall = h * 0.37;
    return tall < w * 0.8 ? tall : w * 0.8;
  }

  /// The Play button's height (its width is 2.9 times this).
  double get playHeight => (h * 0.085).clamp(58.0, 100.0);

  /// The space below the hill, above the home bar.
  double get _bottomSpace => h - padding.bottom - crestY;

  /// The middle of the Play button.
  double get playCenterY => crestY + _bottomSpace * 0.29;

  /// The size of the small round buttons.
  double get smallButtonSize => playHeight * 0.7;

  /// The middle of the small round buttons (their labels go underneath).
  double get rowCenterY => crestY + _bottomSpace * 0.60;

  /// The credits' text size.
  double get creditsSize => (h * 0.016).clamp(11.0, 18.0);

  /// How far above the screen's bottom edge the credits sit: just above
  /// the home bar.
  double get creditsBottom => padding.bottom + 4;
}
