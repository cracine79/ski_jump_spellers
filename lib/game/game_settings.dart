/// Settings you might want to tweak while play-testing.
abstract final class GameSettings {
  /// Seconds from the gapped word appearing above the skier until the
  /// jumps reach the skier. The word appears after the hype line, while
  /// the sentence is still being said, so some of this is listening.
  ///
  /// The jumps start out of sight over the top of the screen (their
  /// letters already floating at the top), then come into view, and the
  /// skier speeds up all the way in to [takeoffSpeed]. Raise this for more
  /// thinking time.
  static const double jumpLeadSeconds = 6.5;

  /// The least quiet time, in seconds, between the sentence ending and
  /// the jumps reaching the skier: after a long sentence the jumps come
  /// later than [jumpLeadSeconds], so nobody has to jump while the voice
  /// is still talking.
  static const double quietBeforeJump = 3.0;

  /// How fast the skier hits the jump, compared with normal: the speed
  /// builds up to this as the jumps come in.
  static const double takeoffSpeed = 1.35;

  // ── Speed through a run ──────────────────────────────────────
  //
  // "Pace" is how fast the slope goes compared with normal (1.0). It goes
  // up a little with every right answer and down after a wipeout, always
  // staying between [minPace] and [maxPace].

  static const double startPace = 1.0;
  static const double minPace = 0.8;
  static const double maxPace = 1.8;
  static const double paceUpPerCorrect = 0.08;
  static const double paceDownPerWipeout = 0.15;

  /// Extra speed by the finish line, in %, on top of the pace. It builds
  /// up through the course (gently at first, most in the last few words),
  /// so the end of a run feels faster. 40 means 40% faster at the end.
  static const int endSpeedUp = 40;

  /// The speed limit, compared with normal. It starts low
  /// ([speedLimitAtStart]) and rises steadily through the course to
  /// [topSpeed] at the finish, so a perfect run ends super fast but the
  /// first words stay calm. (Both are in the debug panel.)
  static const double speedLimitAtStart = 1.2;
  static const double topSpeed = 2.5;

  /// Each snowflake picked up adds this much to the pace; each obstacle
  /// hit takes this much off (on top of the short slow-down). Kept small
  /// so spelling right is what makes you fastest.
  static const double paceUpPerSnowflake = 0.005;
  static const double paceDownPerHit = 0.05;

  /// Time in the air for a jump: [airTimeSlow] at normal speed, up to
  /// [airTimeFast] at [topSpeed]. Faster = longer, further jumps.
  static const double airTimeSlow = 1.0;
  static const double airTimeFast = 1.3;

  // ── Speedometer and jump distance ─────────────────────────────

  /// What the speedometer shows at normal speed (1.0), in mph. Everything
  /// else is in proportion: at 2.5× it shows 2.5 times this.
  static const double mphAtNormal = 20;

  /// Jump distance in feet = this × speed at takeoff × seconds in the air.
  static const double feetPerJumpUnit = 30;

  /// The top of the speedometer's dial, in mph.
  static const double speedometerMax = 70;

  // ── The course ───────────────────────────────────────────────

  /// Words in one course. After the last one the skier crosses the
  /// finish line. (The debug panel can change this while testing: see
  /// DebugTweaks.)
  static const int wordsPerCourse = 5;

  // ── The landing reveal ───────────────────────────────────────
  // While in the air, the mist lifts and the camera pans down so the
  // landing comes into view. (Also in the debug panel.)

  /// How far the camera pans down at the top of the jump, in % of the
  /// screen's height.
  static const int cameraPanPercent = 12;

  /// When the mist starts lifting, in % of the time in the air.
  static const int landingRevealStart = 5;

  /// How long the mist takes to lift, in % of the time in the air.
  static const int landingRevealLength = 30;

  // ── After each answer ────────────────────────────────────────

  /// Seconds the finished word stays on its sign after a right answer
  /// (counted from touchdown), before it fades out.
  static const double wordHoldAfterCorrect = 2.0;

  /// Seconds the corrected word stays on its sign after a wrong answer,
  /// with the right letters in green. The word is said once meanwhile.
  static const double wordHoldAfterWrong = 3.5;

  /// Seconds for the word sign to fade out.
  static const double wordFadeOut = 0.45;

  /// A short breather between one word clearing and the next one's
  /// announcement, in seconds.
  static const double pauseBetweenWords = 0.6;

  // ── Lives and score ──────────────────────────────────────────

  /// Lives at the start of a run. A wipeout loses one.
  static const int startingLives = 3;

  /// Points for each right answer.
  static const int pointsPerWord = 100;

  /// Points for each snowflake picked up on the slope and kept (not the
  /// bonus snowflakes for right answers: those already come from
  /// spelling). Kept small so spelling stays what matters most: on a
  /// 5-word run, every snowflake adds about a third of a perfect
  /// spelling score.
  static const int pointsPerSnowflake = 2;

  // ── Stars for a run (see RunRating) ─────────────────────────────

  /// A run's rating mixes how well the words went (points, out of the
  /// most possible) and snowflakes (out of the most there were to get).
  /// This is the points' share; the snowflakes' share is the rest.
  static const double starPointsWeight = 0.8;

  /// Rating needed for 2 stars and for 3 (0 to 1). Only a finished course
  /// earns any stars; 3 also needs at least [threeStarMinWords] words.
  /// With spelling at 80%: every word right plus 40% of the slope's
  /// snowflakes is 3 stars (0.8 + 0.2 × 0.4 = 0.88); one word wrong
  /// can't reach 3 even with every snowflake.
  static const double twoStarRating = 0.55, threeStarRating = 0.88;
  static const int threeStarMinWords = 5;

  // ── Snowflakes to collect ──────────────────────────────────────
  // Frequency, line length and pickup radius can also be changed in the
  // debug panel while play-testing.

  /// How often snowflakes appear, from 0 (never) to 10 (lots).
  static const int snowflakeFrequency = 5;

  /// Snowflakes in a line (singles are always 1).
  static const int snowflakeLineLength = 5;

  /// How close the skier has to get to pick one up, as a percentage of a
  /// lane's width, measured from the middle of the skier to the middle of
  /// the snowflake. A snowflake is about 35% of a lane wide, so 45 is
  /// generous: a near miss still counts.
  static const int snowflakePickupRadius = 45;

  /// Bonus snowflakes for a right jump: [snowflakeBonus], plus
  /// [snowflakeBonusPerStreak] for each answer in the current streak
  /// (counting this one).
  static const int snowflakeBonus = 5, snowflakeBonusPerStreak = 1;

  /// Length of the clear runway before the jumps, where snowflakes never
  /// go, in depth units (0.25 is about the bottom half of the screen).
  static const double snowflakeRunway = 0.25;

  // ── Obstacles ──────────────────────────────────────────────────
  // All of these can also be changed in the debug panel.

  /// How many obstacles, from 0 (none) to 10 (lots). Fewer while a word
  /// is being spelled ([obstacleWordPhaseShare]), and fewer at the start
  /// of a run than near the end.
  static const int obstacleDensity = 4;

  /// How obstacle density builds up through a run: [obstacleDensity] is
  /// multiplied by [obstacleStartShare] at the start, rising to
  /// [obstacleEndShare] by the finish (in tenths in the debug panel).
  /// With the defaults (4, 0.4, 2.8): about 1.6 at the start, 11 at the end.
  static const double obstacleStartShare = 0.4;
  static const double obstacleEndShare = 2.8;

  /// The closest two rows of obstacles can be by the finish, in depth
  /// units (0.4 at the start is about a second at normal speed). They
  /// close up through the run. 0.15 is a quick-fire scramble at the end.
  static const double obstacleEndGap = 0.15;

  /// While a word is being announced and spelled, obstacles come this
  /// much as often as in between words.
  static const double obstacleWordPhaseShare = 0.5;

  /// Hitbox size, as a percentage of the obstacle's drawn width. Below
  /// 100 so that just clipping the edge doesn't count.
  static const int obstacleHitbox = 70;

  /// After a hit, how much slower (percent) for a moment.
  static const int obstacleSlowdown = 35;

  /// After a hit, the share of this run's snowflakes lost (percent),
  /// never fewer than [snowflakeLossMin] or more than [snowflakeLossMax]
  /// (and never more than you have).
  static const int snowflakeLossPercent = 20;
  static const int snowflakeLossMin = 5, snowflakeLossMax = 25;

  /// After a hit, how long the skier can't be hit again, in tenths of a
  /// second (10 = 1 second).
  static const int invincibleTenths = 10;

  /// Clear snow kept after a landing before obstacles start again
  /// (depth units, beyond the top of the screen).
  static const double obstacleClearAfterLanding = 0.3;

  /// Extra points for each answer in a row after the first: the 2nd in a
  /// row gets +50, the 3rd +100, and so on, up to [maxStreakBonus].
  static const int streakBonusStep = 50;
  static const int maxStreakBonus = 400;

  /// From this many right answers in a row, every jump is a super trick
  /// (a backflip or a 720). 3 or more in a row gets a 360.
  static const int superTrickStreak = 5;

  // ── Bonus word ───────────────────────────────────────────────
  // Every word in the course right: one more, harder word. Spelled
  // right, it's a giant jump where the player picks the trick.

  /// Extra points for spelling the bonus word right (on top of the
  /// course's points: they don't change the stars).
  static const int bonusWordPoints = 300;

  /// Extra snowflakes for spelling the bonus word right.
  static const int bonusWordSnowflakes = 25;

  /// Seconds to pick a trick on the bonus jump, before one is picked for
  /// the player.
  static const double trickChoiceSeconds = 5;

  /// Real seconds the skier hangs in the air doing the picked bonus
  /// trick, before coming down (the trick also fills the way down).
  static const double trickHangSeconds = 1.6;

  // ── Floating letters ─────────────────────────────────────────

  /// How far down the screen (0 = top, 1 = bottom) the floating letters
  /// wait while their jumps are still out of sight.
  static const double lettersWaitAt = 0.22;
}
