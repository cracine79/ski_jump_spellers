/// The skiers a player can unlock by collecting stars.
///
/// Edit this list to add characters or change how many stars each one
/// needs. Only [hasArt] characters have their own pictures so far (and
/// only they can be picked to ski as); the others show [emoji] as a
/// stand-in until their art is ready.
class SkiCharacter {
  const SkiCharacter({
    required this.id,
    required this.name,
    required this.starsNeeded,
    this.emoji = '',
    this.artFolder,
    this.waveFrames = const [],
  });

  /// Saved on the device, so don't change it once it's been used.
  final String id;
  final String name;

  /// Lifetime stars needed to unlock this character (0 = from the start).
  final int starsNeeded;

  /// Stand-in picture until the character's art is drawn.
  final String emoji;

  /// The folder with the character's sprite sheet (made by
  /// tools/build_skier_sheet.py), or null if they have no art yet.
  final String? artFolder;

  /// The two pictures of the character waving on the start screen (made
  /// by tools/build_homepage_art.py).
  final List<String> waveFrames;

  /// True if the character has their own sprite sheet.
  bool get hasArt => artFolder != null;
}

const List<SkiCharacter> characters = [
  // The id 'skier' is from before Zack had his name: it's saved on
  // devices, so it stays.
  SkiCharacter(
    id: 'skier',
    name: 'Zack',
    starsNeeded: 0,
    artFolder: 'assets/characters/skier/',
    waveFrames: [
      'assets/Homepage/title/title_wave_1.png',
      'assets/Homepage/title/title_wave_2.png',
    ],
  ),
  SkiCharacter(
    id: 'ruby',
    name: 'Ruby',
    starsNeeded: 0,
    artFolder: 'assets/characters/girl_skier/',
    waveFrames: [
      'assets/Homepage/title/ruby_wave_1.png',
      'assets/Homepage/title/ruby_wave_2.png',
    ],
  ),
  SkiCharacter(id: 'fox', name: 'Frosty Fox', starsNeeded: 6, emoji: '🦊'),
  SkiCharacter(
    id: 'penguin',
    name: 'Pip the Penguin',
    starsNeeded: 15,
    emoji: '🐧',
  ),
  SkiCharacter(
    id: 'bear',
    name: 'Bobble Bear',
    starsNeeded: 30,
    emoji: '🐻‍❄️',
  ),
  SkiCharacter(id: 'snowman', name: 'Snowy', starsNeeded: 50, emoji: '⛄'),
];

/// Characters unlocked by going from [before] to [after] lifetime stars,
/// in the order they unlock.
List<SkiCharacter> unlockedBetween(int before, int after) => [
  for (final c in characters)
    if (c.starsNeeded > before && c.starsNeeded <= after) c,
];

/// Whether [c] is unlocked with [stars] lifetime stars.
bool isUnlocked(SkiCharacter c, int stars) => stars >= c.starsNeeded;

/// The character with this [id], or the first one if there's none (for
/// example a character that was removed).
SkiCharacter characterById(String id) => characters.firstWhere(
  (c) => c.id == id && c.hasArt,
  orElse: () => characters.first,
);
