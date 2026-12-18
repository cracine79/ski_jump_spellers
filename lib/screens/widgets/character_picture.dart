import 'package:material_ui/material_ui.dart';

import '../../data/characters.dart';
import '../../game/theme.dart';
import 'hud.dart';

/// A character's face in a round sticker. Uses the character's own art
/// if it has some, otherwise its stand-in emoji. A [locked] character is
/// greyed out with a padlock.
class CharacterPicture extends StatelessWidget {
  const CharacterPicture({
    super.key,
    required this.character,
    this.size = 96,
    this.locked = false,
  });

  final SkiCharacter character;
  final double size;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final face = character.hasArt
        ? SkierPortrait(
            portrait: 5,
            size: size * 0.9,
            folder: character.artFolder,
          )
        : Text(
            character.emoji,
            style: TextStyle(fontSize: size * 0.58, height: 1),
          );
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: locked ? Palette.snowShade : Palette.skyLight,
        border: Border.all(color: Palette.ink, width: size / 24),
      ),
      child: locked
          ? Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: 0.25,
                  child: ColorFiltered(
                    // Locked characters are a grey shadow of themselves.
                    colorFilter: const ColorFilter.matrix([
                      0.33, 0.33, 0.33, 0, 0, //
                      0.33, 0.33, 0.33, 0, 0, //
                      0.33, 0.33, 0.33, 0, 0, //
                      0, 0, 0, 1, 0,
                    ]),
                    child: face,
                  ),
                ),
                Icon(Icons.lock_rounded, color: Palette.ink, size: size * 0.4),
              ],
            )
          : face,
    );
  }
}
