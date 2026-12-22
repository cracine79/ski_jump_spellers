import '../game/skier_moves.dart';

/// The skiers a player can unlock by collecting stars.
///
/// Edit this list to add characters or change how many stars each one
/// needs. Only [hasArt] characters (with a sprite sheet) can be picked to
/// ski as. Characters with [waveFrames] show that picture on the
/// Characters screen even while locked, so players can see who they're
/// earning stars for; the others show [emoji] until their art is ready.
class SkiCharacter {
  const SkiCharacter({
    required this.id,
    required this.name,
    required this.starsNeeded,
    this.emoji = '',
    this.artFolder,
    this.waveFrames = const [],
    this.waveAspect = 556 / 708,
    this.sound,
    this.tricks = const [],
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

  /// The waving pictures' width divided by their height.
  final double waveAspect;

  /// The character's own sound, in assets/audio/ (e.g. the husky's howl),
  /// played when they're unlocked or tapped. Null for none.
  final String? sound;

  /// The character's own tricks: an everyday one and a super one.
  final List<SignatureTrick> tricks;

  /// The three pictures of the character throwing a snowball at the
  /// screen (packing it, winding up, thrown), made by
  /// tools/build_snowball_art.py next to the waving ones. They're bigger
  /// than the waving pictures (see IdleSkier.snowballPadSide).
  List<String> get snowballFrames => waveFrames.isEmpty
      ? const []
      : [
          for (var n = 1; n <= 3; n++)
            waveFrames.first.replaceFirst('_wave_1', '_snowball_$n'),
        ];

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
    tricks: [
      SignatureTrick('sky_sprint', 'SKY SPRINT!'),
      SignatureTrick.superTrick('super_zack', 'SUPER ZACK!', count: 4),
      SignatureTrick.bonus('ski_juggler', 'SKI JUGGLER!'),
      SignatureTrick.bonus('helicopter', 'HELICOPTER!'),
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
    tricks: [
      SignatureTrick('hair_flip', 'HAIR FLIP!'),
      SignatureTrick.superTrick('cartwheel', 'CARTWHEEL!'),
      SignatureTrick.bonus('ribbon_twirl', 'RIBBON TWIRL!'),
      SignatureTrick.bonus('unicorn_roll', 'UNICORN RUBY!', picture: 6),
    ],
  ),
  // The animals, unlocked with stars.
  SkiCharacter(
    id: 'penny',
    name: 'Penny',
    starsNeeded: 5,
    emoji: '🐧',
    artFolder: 'assets/characters/Penny/',
    waveFrames: [
      'assets/Homepage/title/penny_wave_1.png',
      'assets/Homepage/title/penny_wave_2.png',
    ],
    waveAspect: 588 / 712,
    sound: 'animals/penguin.m4a',
    tricks: [
      SignatureTrick('flap_flap', 'FLAP FLAP!'),
      SignatureTrick.superTrick('torpedo', 'TORPEDO!'),
      SignatureTrick.bonus('jetpack_penny', 'JETPACK PENNY!'),
      SignatureTrick.bonus('surfs_up', "SURF'S UP!"),
    ],
  ),
  SkiCharacter(
    id: 'benny',
    name: 'Benny',
    starsNeeded: 15,
    emoji: '🐻‍❄️',
    artFolder: 'assets/characters/Benny/',
    waveFrames: [
      'assets/Homepage/title/benny_wave_1.png',
      'assets/Homepage/title/benny_wave_2.png',
    ],
    waveAspect: 583 / 701,
    sound: 'animals/bear.m4a',
    tricks: [
      SignatureTrick('big_roar', 'BIG ROAR!'),
      SignatureTrick.superTrick('bear_roll', 'BEAR ROLL!'),
      SignatureTrick.bonus('beach_bear', 'BEACH BEAR!'),
      SignatureTrick.bonus('ballerina_benny', 'BALLERINA BENNY!'),
    ],
  ),
  SkiCharacter(
    id: 'moose',
    name: 'Maple',
    starsNeeded: 30,
    emoji: '🫎',
    artFolder: 'assets/characters/Maple/',
    waveFrames: [
      'assets/Homepage/title/maple_wave_1.png',
      'assets/Homepage/title/maple_wave_2.png',
    ],
    waveAspect: 544 / 707,
    sound: 'animals/moose.m4a',
    tricks: [
      SignatureTrick('antler_grab', 'ANTLER GRAB!'),
      SignatureTrick.superTrick('whirlybird', 'WHIRLYBIRD!'),
      SignatureTrick.bonus('magic_maple', 'MAGIC MAPLE!'),
      SignatureTrick.bonus('antler_lights', 'ANTLER LIGHTS!'),
    ],
  ),
  SkiCharacter(
    id: 'yeti',
    name: 'Yeti',
    starsNeeded: 50,
    emoji: '👣',
    artFolder: 'assets/characters/Yeti/',
    waveFrames: [
      'assets/Homepage/title/yeti_wave_1.png',
      'assets/Homepage/title/yeti_wave_2.png',
    ],
    waveAspect: 672 / 716,
    sound: 'animals/yeti.m4a',
    tricks: [
      SignatureTrick('fluff_puff', 'FLUFF PUFF!'),
      SignatureTrick.superTrick('yeti_tornado', 'YETI TORNADO!'),
      SignatureTrick.superTrick('backflip', 'DOUBLE BACKFLIP!', repeat: 2),
      SignatureTrick.bonus('freebird', 'FREEBIRD!'),
      SignatureTrick.bonus('snowball_surprise', 'SNOWBALL RIDER!'),
    ],
  ),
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
