import 'package:material_ui/material_ui.dart';

import '../data/characters.dart';
import '../game/theme.dart';
import '../logic/app_settings.dart';
import '../logic/star_bank.dart';
import '../services/sound_effects.dart';
import 'widgets/character_picture.dart';
import 'widgets/storybook.dart';

/// Every character, unlocked or not, with how many stars each one needs.
/// Tap an unlocked character with art (Zack or Ruby, so far) to ski as
/// them: the chosen one is highlighted.
class CharactersScreen extends StatelessWidget {
  const CharactersScreen({super.key, this.starBank});

  /// Where the lifetime stars are kept. Left out, it's the device.
  final StarBank? starBank;

  @override
  Widget build(BuildContext context) {
    final bank = starBank ?? DeviceStarBank();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Palette.sky, Palette.skyLight, Palette.sunsetLilac],
          ),
        ),
        child: SafeArea(
          child: FutureBuilder<int>(
            future: bank.total(),
            builder: (context, snapshot) {
              final stars = snapshot.data ?? 0;
              return Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: [
                        IconButton(
                          iconSize: 28,
                          style: IconButton.styleFrom(
                            backgroundColor: Palette.snowHighlight,
                            foregroundColor: Palette.ink,
                            side: const BorderSide(
                              color: Palette.ink,
                              width: 3,
                            ),
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                          tooltip: 'Back',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        const Spacer(),
                        const Icon(
                          Icons.star_rounded,
                          color: Palette.yellow,
                          size: 36,
                          shadows: [
                            Shadow(color: Palette.ink, offset: Offset(0, 2)),
                          ],
                        ),
                        const SizedBox(width: 4),
                        OutlinedTitle(
                          '$stars',
                          fill: Palette.yellow,
                          fontSize: 30,
                        ),
                      ],
                    ),
                  ),
                  const FittedBox(
                    child: OutlinedTitle(
                      'CHARACTERS',
                      fill: Palette.snowHighlight,
                      fontSize: 44,
                    ),
                  ),
                  const Text(
                    'Tap a skier to pick them!',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Palette.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: GridView.extent(
                      maxCrossAxisExtent: 200,
                      padding: const EdgeInsets.all(16),
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 0.8,
                      children: [
                        for (final c in characters)
                          ValueListenableBuilder<String>(
                            valueListenable: AppSettings.characterId,
                            builder: (context, chosen, _) => _CharacterCard(
                              character: c,
                              stars: stars,
                              chosen: c.id == chosen,
                            ),
                          ),
                      ],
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
}

class _CharacterCard extends StatelessWidget {
  const _CharacterCard({
    required this.character,
    required this.stars,
    required this.chosen,
  });

  final SkiCharacter character;
  final int stars;

  /// True for the character the player skis as.
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final unlocked = isUnlocked(character, stars);
    // Only characters with their own pictures can be skied as.
    final canPick = unlocked && character.hasArt;
    final card = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: chosen ? Palette.yellow : Palette.snowHighlight,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Palette.ink, width: chosen ? 5 : 3),
        boxShadow: const [BoxShadow(color: Palette.ink, offset: Offset(0, 5))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: FittedBox(
              child: CharacterPicture(character: character, locked: !unlocked),
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            child: Text(
              unlocked ? character.name : '???',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Palette.ink,
              ),
            ),
          ),
          if (!unlocked)
            FittedBox(
              child: Row(
                children: [
                  const Icon(
                    Icons.star_rounded,
                    color: Palette.yellow,
                    size: 22,
                  ),
                  Text(
                    ' ${character.starsNeeded} stars',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Palette.ink,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
    if (!canPick) {
      // An unlocked animal: tap to hear them.
      if (!unlocked || character.sound == null) return card;
      return Semantics(
        button: true,
        label: 'Hear ${character.name}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => MenuSounds.animal(character),
          child: card,
        ),
      );
    }
    return Semantics(
      button: true,
      selected: chosen,
      label: chosen ? '${character.name}, picked' : 'Pick ${character.name}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => AppSettings.setCharacter(character),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: card),
            if (chosen)
              Positioned(
                top: -8,
                right: -8,
                child: Container(
                  decoration: BoxDecoration(
                    color: Palette.pine,
                    shape: BoxShape.circle,
                    border: Border.all(color: Palette.ink, width: 3),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Palette.snowHighlight,
                    size: 26,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
