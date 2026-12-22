import 'dart:math';

// Every animation the skier can play, and the tricks, in one place.
// Frame names come from skier_sheet.json (made by
// tools/build_skier_sheet.py): an animation name and a number, like
// "landing_2".

/// One animation: which frames, how long each one shows (seconds), and
/// whether it loops.
class SkierMove {
  /// [frames] and [stepTimes] must be the same length (a test checks).
  const SkierMove(this.frames, this.stepTimes, {this.loop = false});

  /// [count] frames of animation [name], each shown for [step] seconds.
  SkierMove.even(String name, int count, double step, {bool loop = false})
    : this(
        [for (var i = 1; i <= count; i++) '${name}_$i'],
        List.filled(count, step),
        loop: loop,
      );

  final List<String> frames;
  final List<double> stepTimes;
  final bool loop;

  double get duration => stepTimes.fold(0, (a, b) => a + b);
}

abstract final class SkierMoves {
  /// Gliding along: loops slowly, swaying left, centre, right, centre.
  /// (Frame 1 leans left, 2 is centred, 3 leans right.)
  static const glide = SkierMove(
    ['glide_cycle_1', 'glide_cycle_2', 'glide_cycle_3', 'glide_cycle_2'],
    [0.25, 0.25, 0.25, 0.25],
    loop: true,
  );

  /// Shown while sliding over to another lane.
  static final turnLeft = SkierMove.even('turn_left', 1, 1);
  static final turnRight = SkierMove.even('turn_right', 1, 1);

  /// Crouching on the ramp: start, deep crouch, spring up. (Picked by how
  /// far up the ramp we are, not by time.)
  static const crouch = ['crouch_1', 'crouch_2', 'crouch_3'];

  /// Touching down after a clean jump.
  static const landing = SkierMove(
    ['landing_1', 'landing_2', 'landing_3'],
    [0.08, 0.12, 0.14],
  );

  /// After a clean landing.
  static const fistPump = SkierMove(
    ['fist_pump_1', 'fist_pump_2', 'fist_pump_3'],
    [0.12, 0.4, 0.2],
  );

  /// Hitting something: a wobble, then back to gliding.
  static final stumble = SkierMove.even('stumble', 4, 0.15);

  /// A bigger, slower wobble (after hitting a log).
  static final bigStumble = SkierMove.even('stumble', 4, 0.21);

  /// Skidding round on an ice patch: one quick spin.
  static final spinOut = SkierMove.even('spin360', 8, 0.065);

  /// A crash after a wrong answer. ← To use new wipeout art, change this
  /// one line: the frames and how long each shows. The game waits for it
  /// to finish (see [SkierMove.duration]) before the skier can steer again.
  static const wipeout = SkierMove(
    [
      'wipeout_1',
      'wipeout_2',
      'wipeout_3',
      'wipeout_4',
      'wipeout_5',
      'wipeout_6',
    ],
    [0.18, 0.2, 0.2, 0.35, 0.42, 0.25],
  );

  // ── Landing in a hazard (see Skier.hazardLanding) ──────────────

  /// Moguls: wobbling over the bumps (with hops), before the wipeout.
  static const mogulBumps = SkierMove(
    ['stumble_1', 'stumble_2', 'stumble_3', 'stumble_2'],
    [0.22, 0.22, 0.22, 0.22],
  );

  /// Deep powder: a faceplant, then held there, buried.
  static const faceplant = SkierMove(['wipeout_1', 'wipeout_4'], [0.16, 1.1]);

  /// Popping back up (out of the powder or free of the fence).
  static const popOut = SkierMove(['wipeout_6'], [0.45]);

  /// Hay bales: arms out while boinging off them.
  static const boing = SkierMove(['stumble_2', 'stumble_3'], [0.32, 0.3]);

  /// Down in a heap, dazed, then up again.
  static const sitDazed = SkierMove(
    ['wipeout_4', 'wipeout_5', 'wipeout_6'],
    [0.2, 0.55, 0.35],
  );

  /// Safety fence: wriggling to get free.
  static const tangled = SkierMove(
    [
      'stumble_3',
      'stumble_1',
      'stumble_3',
      'stumble_1',
      'stumble_3',
      'stumble_4',
    ],
    [0.2, 0.2, 0.2, 0.2, 0.2, 0.2],
  );

  /// Frozen pond: a long spin-out, twice round.
  static final iceSpin = SkierMove([
    for (var round = 0; round < 2; round++)
      for (var i = 1; i <= 8; i++) 'spin360_$i',
  ], List.filled(16, 0.075));

  /// Dazed, then up again.
  static const dazed = SkierMove(['wipeout_5', 'wipeout_6'], [0.45, 0.35]);

  /// In the air after a wrong answer, once the letters turn red: a flail.
  static const flail = SkierMove(['stumble_3'], [1]);

  /// Crossing the finish line: skid to a stop, then hold the last frame.
  static final finishStop = SkierMove.even('finish_stop', 4, 0.16);
}

/// A mid-air trick: its name for the screen, and its frames, each with a
/// share of the trick's time. The shares are stretched to fit however
/// long the skier is in the air.
class Trick {
  const Trick(
    this.name,
    this.keys, {
    this.isSuper = false,
    this.signature = false,
    this.picture,
  });

  /// The frame for its button in the bonus trick picker, if not the
  /// usual one (see [pictureFrame]).
  final String? picture;

  /// Shown on screen in big letters, e.g. "360 TAIL GRAB!".
  final String name;

  /// Each frame and its share of the time (they needn't add up to 1).
  final List<(String, double)> keys;

  /// A super trick (streak of 5 or more): higher, with a bigger party.
  final bool isSuper;

  /// The character's own trick (see [SignatureTrick]).
  final bool signature;

  /// The trick as an animation lasting [seconds].
  SkierMove fitTo(double seconds) {
    final total = keys.fold(0.0, (sum, k) => sum + k.$2);
    return SkierMove(
      [for (final k in keys) k.$1],
      [for (final k in keys) max(0.001, k.$2 / total * seconds)],
    );
  }

  static const grabs = {
    'tail_grab': 'TAIL GRAB',
    'spread_eagle': 'SPREAD EAGLE',
    'iron_cross': 'IRON CROSS',
  };

  /// A grab: ease in with frames 1–2, hold frame 3 for most of the time,
  /// frame 4 just before landing.
  static List<(String, double)> _grab(String name, {bool skipFirst = false}) =>
      [
        if (!skipFirst) ('${name}_1', 0.12),
        ('${name}_2', 0.12),
        ('${name}_3', 0.6),
        ('${name}_4', 0.16),
      ];

  /// One spin: all 8 frames, evenly. [share] is the share of each frame.
  static List<(String, double)> _spin({double share = 1}) => [
    for (var i = 1; i <= 8; i++) ('spin360_$i', share),
  ];

  /// A backflip, a super trick every character can do.
  static final backflip = Trick('BACKFLIP!', [
    for (var i = 1; i <= 8; i++) ('backflip_$i', 1.0),
  ], isSuper: true);

  /// Two spins, a super trick every character can do.
  static final spin720 = Trick('720!', [..._spin(), ..._spin()], isSuper: true);

  /// The tricks to choose from on the bonus jump: the character's own
  /// super tricks first, then the backflip and the 720, three in all.
  /// The three tricks to pick from on the bonus jump: the character's
  /// super trick done twice ("DOUBLE CARTWHEEL!"), then their two bonus
  /// tricks (only ever done here).
  /// Without bonus tricks, their other super tricks, then a backflip and
  /// a 720, fill the rest.
  static List<Trick> bonusChoices({List<SignatureTrick> signature = const []}) {
    final supers = [
      for (final s in signature)
        if (s.isSuper && !s.isBonus) s.trick,
    ];
    return [
      ...supers.take(1).map((t) => t.doubled),
      for (final s in signature)
        if (s.isBonus) s.trick,
      ...supers.skip(1),
      backflip,
      spin720,
    ].take(3).toList();
  }

  /// The trick done twice in a row: "DOUBLE CARTWHEEL!".
  Trick get doubled => Trick(
    'DOUBLE ${name.replaceFirst(RegExp(r'^DOUBLE '), '')}',
    [...keys, ...keys],
    isSuper: isSuper,
    signature: signature,
    picture: pictureFrame,
  );

  /// The frame that shows the trick best, for a button: the held pose of
  /// a grab, the middle of a flip. (The 720 is all spin frames: one
  /// three-quarters round.)
  String get pictureFrame =>
      picture ??
      (keys.every((k) => k.$1.startsWith('spin360_'))
          ? 'spin360_3'
          : keys[keys.length ~/ 2].$1);

  /// How often a character's own trick is picked over the shared ones.
  static const signatureChance = 0.4;

  /// The trick for a right answer that makes the streak [streak]:
  ///  1–2:  one grab, or the character's everyday trick
  ///  3–4:  a 360, or a 360 into a grab
  ///  5+:   a backflip or a 720, or the character's super trick
  /// [signature] is the character's own tricks (see [SignatureTrick]).
  static Trick forStreak(
    int streak,
    Random random, {
    List<SignatureTrick> signature = const [],
  }) {
    T pick<T>(List<T> list) => list[random.nextInt(list.length)];
    final grab = pick(grabs.keys.toList());
    // (Bonus tricks are only for the bonus jump.)
    final own = signature
        .where((s) => !s.isBonus && s.isSuper == (streak >= 5))
        .toList();
    if (streak <= 2 || streak >= 5) {
      if (own.isNotEmpty && random.nextDouble() < signatureChance) {
        return pick(own).trick;
      }
    }

    if (streak >= 5) return random.nextBool() ? backflip : spin720;
    if (streak >= 3) {
      return random.nextBool()
          ? Trick('360!', _spin())
          : Trick('360 ${grabs[grab]}!', [
              // The spin takes a bit over half the time, then the grab.
              ..._spin(share: 0.08),
              ..._grab(grab, skipFirst: true).map((k) => (k.$1, k.$2 * 0.6)),
            ]);
    }
    return Trick('${grabs[grab]}!', _grab(grab));
  }
}

/// A trick only one character can do, drawn in `raw/<frames>.png` and cut
/// into the sheet by tools/build_skier_sheet.py.
class SignatureTrick {
  /// An everyday trick (streaks of 1–2): 4 frames, held like a grab.
  const SignatureTrick(this.frames, this.name)
    : count = 4,
      isSuper = false,
      isBonus = false,
      repeat = 1,
      picture = null;

  /// A super trick (streaks of 5+). 4 frames are held like a grab; more
  /// are played evenly, like a spin. [repeat] plays them more than once
  /// (the Yeti's double backflip).
  const SignatureTrick.superTrick(
    this.frames,
    this.name, {
    this.count = 8,
    this.repeat = 1,
  }) : isSuper = true,
       isBonus = false,
       picture = null;

  /// A bonus trick: only on the bonus jump, after a perfect run, picked
  /// by the player. 8 frames, played evenly. [picture] is the frame
  /// (1–8) for its button, if not the middle one.
  const SignatureTrick.bonus(this.frames, this.name, {this.picture})
    : count = 8,
      repeat = 1,
      isSuper = true,
      isBonus = true;

  /// The animation's name on the sheet, e.g. "sky_sprint".
  final String frames;

  /// Shown on screen, e.g. "SKY SPRINT!".
  final String name;
  final int count;
  final bool isSuper;
  final bool isBonus;
  final int repeat;
  final int? picture;

  /// How long each of a bonus trick's 8 frames is shown, compared.
  static const _bonusShares = [0.6, 0.8, 1.3, 1.5, 1.5, 1.3, 0.8, 0.6];

  /// Every frame name, in order.
  List<String> get frameNames => [
    for (var i = 1; i <= count; i++) '${frames}_$i',
  ];

  Trick get trick => Trick(
    name,
    [
      for (var r = 0; r < repeat; r++)
        if (count == 4)
          ...Trick._grab(frames)
        else if (isBonus)
          // Quick in and out; the middle (the show) lingers.
          for (final (i, f) in frameNames.indexed) (f, _bonusShares[i])
        else
          for (final f in frameNames) (f, 1.0),
    ],
    isSuper: isSuper,
    signature: true,
    picture: picture == null ? null : '${frames}_$picture',
  );
}
