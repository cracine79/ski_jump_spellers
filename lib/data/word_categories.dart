/// The groups of built-in words, by school grade: each one practises one
/// kind of spelling (one or more patterns, the `pattern` of each word).
///
/// Each has a fun [name] for kids and a plain [about] for grown-ups. Grades
/// 1–4. Not every category has words yet: 2nd grade is filled in first.
class WordCategory {
  const WordCategory({
    required this.id,
    required this.grade,
    required this.name,
    required this.about,
    required this.patterns,
  });

  final String id;

  /// School grade, 1 to 4.
  final int grade;

  /// What kids see, e.g. "Magic E".
  final String name;

  /// What it practises, for grown-ups, e.g. "silent e (kite, cake)".
  final String about;

  /// The word patterns that belong here.
  final List<String> patterns;
}

const List<WordCategory> wordCategories = [
  // ── 1st grade ──────────────────────────────────────────────────
  WordCategory(
    id: 'short_snappy',
    grade: 1,
    name: 'Short & Snappy',
    about: 'short vowels (jump, frog, sled)',
    patterns: ['short_vowel'],
  ),
  WordCategory(
    id: 'buddy_letters',
    grade: 1,
    name: 'Buddy Letters',
    about: 'sh, ch, th and ck (ship, thin, duck)',
    patterns: ['digraph'],
  ),
  WordCategory(
    id: 'mash_ups',
    grade: 1,
    name: 'Mash-Ups',
    about: 'blends (stop, nest, train)',
    patterns: ['blend'],
  ),
  WordCategory(
    id: 'magic_e',
    grade: 1,
    name: 'Magic E',
    about: 'silent e (kite, cake, bone)',
    patterns: ['silent_e'],
  ),

  // ── 2nd grade ──────────────────────────────────────────────────
  WordCategory(
    id: 'vowel_teams',
    grade: 2,
    name: 'Vowel Teams',
    about: 'ai, ee, ea, oa, igh, ew (rain, boat, night)',
    patterns: ['vowel_team'],
  ),
  WordCategory(
    id: 'bossy_r',
    grade: 2,
    name: 'Bossy R',
    about: 'ar, or, er, ir, ur (star, bird, nurse)',
    patterns: ['r_controlled'],
  ),
  WordCategory(
    id: 'ouch_sounds',
    grade: 2,
    name: 'Ouch Sounds',
    about: 'ou, ow, oi, oy (cloud, owl, coin, toy)',
    patterns: ['ou_ow', 'oi_oy'],
  ),
  WordCategory(
    id: 'catch_fudge',
    grade: 2,
    name: 'Catch & Fudge',
    about: 'tch and dge (catch, bridge)',
    patterns: ['tch_ch', 'dge'],
  ),
  WordCategory(
    id: 'shape_shifters',
    grade: 2,
    name: 'Shape-Shifters',
    about: 'soft c and soft g (city, ice, giant, page)',
    patterns: ['soft_c_g'],
  ),
  WordCategory(
    id: 'wiggle_endings',
    grade: 2,
    name: 'Wiggle Endings',
    about: '-le endings (apple, table, turtle)',
    patterns: ['le_ending'],
  ),
  WordCategory(
    id: 'more_than_one',
    grade: 2,
    name: 'More Than One',
    about: 'plurals: -es, -ies, -ves (boxes, puppies, leaves)',
    patterns: ['plural'],
  ),

  // ── 3rd grade ──────────────────────────────────────────────────
  WordCategory(
    id: 'ninja_letters',
    grade: 3,
    name: 'Ninja Letters',
    about: 'silent letters (knee, write, lamb)',
    patterns: ['silent_letter'],
  ),
  WordCategory(
    id: 'whispery_wh',
    grade: 3,
    name: 'Whispery Wh',
    about: 'wh (whale, wheel, whisper)',
    patterns: ['wh'],
  ),
  WordCategory(
    id: 'double_trouble',
    grade: 3,
    name: 'Double Trouble',
    about: 'doubling before -ing and -ed (hopping, running)',
    patterns: ['doubling'],
  ),
  WordCategory(
    id: 'lazy_vowels',
    grade: 3,
    name: 'Lazy Vowels',
    about: 'the schwa sound (pencil, lemon, about)',
    patterns: ['schwa'],
  ),
  WordCategory(
    id: 'rule_breakers',
    grade: 3,
    name: 'Rule Breakers',
    about: 'tricky words (said, friend, because)',
    patterns: ['tricky'],
  ),

  // ── 4th grade ──────────────────────────────────────────────────
  WordCategory(
    id: 'word_builders',
    grade: 4,
    name: 'Word Builders',
    about: 'endings -ful, -less, -ness, -ly (helpful, careless)',
    patterns: ['suffix'],
  ),
  WordCategory(
    id: 'fresh_starts',
    grade: 4,
    name: 'Fresh Starts',
    about: 'beginnings un-, re-, dis-, mis- (unhappy, redo)',
    patterns: ['prefix'],
  ),
  WordCategory(
    id: 'shun_endings',
    grade: 4,
    name: 'Shun Endings',
    about: '-tion and -sion (nation, vision)',
    patterns: ['tion_sion'],
  ),
  WordCategory(
    id: 'sneaky_sounds',
    grade: 4,
    name: 'Sneaky Sounds',
    about: 'ph and gh (phone, laugh)',
    patterns: ['ph_gh'],
  ),
  WordCategory(
    id: 'i_before_e',
    grade: 4,
    name: 'I Before E',
    about: 'ie and ei (piece, receive)',
    patterns: ['ie_ei'],
  ),
  WordCategory(
    id: 'big_words',
    grade: 4,
    name: 'Big Words',
    about: 'longer words, -ous, -able, -ible (famous, comfortable)',
    patterns: ['big_word'],
  ),
];

/// The category for [pattern], or null if no category has it.
WordCategory? categoryFor(String pattern) {
  for (final c in wordCategories) {
    if (c.patterns.contains(pattern)) return c;
  }
  return null;
}
