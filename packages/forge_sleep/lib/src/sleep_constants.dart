/// Every tunable number of the analysis and the score. A change to a score
/// number bumps [scoreVersion].
abstract final class SleepConstants {
  /// Percentile of a night's known minute activity that normalises to 1.
  static const normaliseHighPercentile = 0.95;

  /// Cole-Kripke weights for minutes -4 to +2 around the scored minute.
  static const coleKripkeWeights = [106, 54, 58, 76, 230, 74, 67];

  /// How many of [coleKripkeWeights] lie before the scored minute.
  static const coleKripkeLead = 4;

  /// Scale P of the weighted sum; a minute is awake when the sum is >= 1.
  static const coleKripkeScale = 0.004;

  /// A wake run this long or shorter between sleep minutes is a movement.
  static const movementMaxMinutes = 1;

  /// The shortest wake run after onset that counts as an awakening.
  static const awakeningMinMinutes = 2;

  /// Unbroken sleep minutes that make an onset.
  static const onsetMinutes = 10;

  /// Deep minutes have activity below this percentile of the night.
  static const deepActivityPercentile = 0.20;

  /// The shortest run of quiet minutes that is deep.
  static const deepMinMinutes = 10;

  /// Minutes without moves needed before a deep run starts.
  static const deepClearMinutes = 5;

  /// A light run shorter than this between two deep runs becomes deep.
  static const deepBridgeMaxMinutes = 5;

  /// Below this many minutes with a move per known hour, the night may be
  /// low signal.
  static const lowSignalMoveMinutesPerHour = 1.0;

  /// At most this 95th-percentile to median ratio, the night may be low
  /// signal.
  static const lowSignalSpread = 1.5;

  /// Smart wake needs this many known minutes so far to normalise the
  /// night's activity.
  static const smartWakeMinKnownMinutes = 30;

  /// Smart wake looks at this many latest whole minutes.
  static const smartWakeRecentMinutes = 5;

  /// Of [smartWakeRecentMinutes], at least this many must be known (not in
  /// a gap) for smart wake to judge them.
  static const smartWakeMinRecentKnown = 3;

  /// A minute with a move, or with at least this normalised activity, is
  /// restless: not deep sleep.
  static const smartWakeRestlessActivity = 0.5;

  /// Activity makes a minute restless only while the night's 95th
  /// percentile is above this many times its median; below, the spread is
  /// noise and only moves count.
  static const smartWakeMinSpread = 1.5;

  /// Smart wake rings once this many of the latest minutes are restless.
  static const smartWakeRestlessMinutes = 2;

  /// The score formula's version, stored with every score.
  static const scoreVersion = 1;

  /// Points for minutes asleep against the goal.
  static const durationPoints = 40.0;

  /// Duration scores zero at this fraction of the goal.
  static const durationZeroFraction = 0.5;

  /// Points for efficiency.
  static const efficiencyPoints = 20.0;

  /// Efficiency scoring full points.
  static const efficiencyFull = 0.90;

  /// Efficiency scoring zero.
  static const efficiencyZero = 0.60;

  /// Points for minutes awake after onset.
  static const continuityPoints = 15.0;

  /// Minutes awake after onset scoring full points.
  static const continuityFullMinutes = 10.0;

  /// Minutes awake after onset scoring zero.
  static const continuityZeroMinutes = 90.0;

  /// Points for latency.
  static const latencyPoints = 10.0;

  /// Latency in minutes scoring full points.
  static const latencyFullMinutes = 20.0;

  /// Latency in minutes scoring zero.
  static const latencyZeroMinutes = 60.0;

  /// Points for bed and wake times near the targets.
  static const regularityPoints = 15.0;

  /// Mean distance from the targets in minutes scoring full points.
  static const regularityFullMinutes = 15.0;

  /// Mean distance from the targets in minutes scoring zero.
  static const regularityZeroMinutes = 120.0;

  /// Days, today included, that sleep debt sums.
  static const sleepDebtDays = 14;
}
