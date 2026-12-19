import 'package:material_ui/material_ui.dart';

import '../data/characters.dart';
import '../game/theme.dart';
import '../logic/app_settings.dart';
import '../logic/star_bank.dart';
import '../services/sound_effects.dart';
import 'widgets/character_picture.dart';
import 'widgets/storybook.dart';

/// Every character, unlocked or not. Locked ones are shown in full
/// colour (so players can see who they're earning stars for) with a
/// padlock and how close they are: "⭐ 3 / 5". Tap an unlocked character
/// with art to ski as them: the chosen one is highlighted.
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
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(child: _Picture(character: character)),
                if (!unlocked)
                  Positioned(
                    top: 0,
                    left: 0,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Palette.snowHighlight,
                        shape: BoxShape.circle,
                        border: Border.all(color: Palette.ink, width: 3),
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        color: Palette.ink,
                        size: 22,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            child: Text(
              character.name,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Palette.ink,
              ),
            ),
          ),
          if (!unlocked)
            _StarProgress(have: stars, need: character.starsNeeded)
          else if (!character.hasArt)
            const FittedBox(
              child: Text(
                'Coming soon to the slopes!',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Palette.inkSoft,
                ),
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

/// The character's picture: them waving if they have that picture (even
/// while locked: the reward to work toward), else their round sticker.
class _Picture extends StatelessWidget {
  const _Picture({required this.character});

  final SkiCharacter character;

  @override
  Widget build(BuildContext context) {
    if (character.waveFrames.isEmpty) {
      return FittedBox(child: CharacterPicture(character: character));
    }
    return Image.asset(
      character.waveFrames.first,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    );
  }
}

/// "⭐ 3 / 5" with a bar filling up toward the stars needed.
class _StarProgress extends StatelessWidget {
  const _StarProgress({required this.have, required this.need});

  final int have, need;

  @override
  Widget build(BuildContext context) {
    final shown = have < need ? have : need;
    return Semantics(
      label: '$shown of $need stars to unlock',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star_rounded, color: Palette.yellow, size: 22),
                Text(
                  ' $shown / $need',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Palette.ink,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Container(
            height: 10,
            decoration: BoxDecoration(
              color: Palette.snowShade,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: Palette.ink, width: 2),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: need <= 0 ? 1 : (shown / need).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: Palette.yellow,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
