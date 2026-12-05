import 'night_analysis.dart';
import 'night_log.dart';
import 'sleep_constants.dart';

/// Whether a smart alarm set for [alarmAt] with a wake [window] should ring
/// at [now], from the epochs of a night still being recorded.
///
/// Only inside the window, from `alarmAt - window` up to but not at
/// [alarmAt]: at the set time the scheduled alarm rings by itself. It rings
/// when the latest minutes are restless (a move, or activity well above the
/// night's median, normalised as [analyseNight] does), which is light sleep
/// or awake rather than deep sleep. On a still night (the phone off the
/// mattress, or a sleeper who barely moves) activity's spread is noise and
/// only moves count. It stays silent while the night so far is too short
/// or the latest minutes are mostly in a gap.
bool smartWakeNow(
  NightLog log, {
  required DateTime now,
  required DateTime alarmAt,
  required Duration window,
}) {
  if (now.isBefore(alarmAt.subtract(window)) || !now.isBefore(alarmAt)) {
    return false;
  }
  // Whole minutes ended by now; epochs written after now are ignored.
  final minuteCount = now.difference(log.startedAt).inMinutes;
  if (minuteCount <= 0) return false;
  final byIndex = {for (final e in log.epochs) e.i: e};
  final activity = List<double?>.filled(minuteCount, null);
  final moves = List<int?>.filled(minuteCount, null);
  for (var m = 0; m < minuteCount; m++) {
    final a = byIndex[2 * m];
    final b = byIndex[2 * m + 1];
    if (a == null || b == null) continue;
    activity[m] = a.activity + b.activity;
    moves[m] = a.moves + b.moves;
  }
  final known = activity.whereType<double>().toList()..sort();
  if (known.length < SleepConstants.smartWakeMinKnownMinutes) return false;
  final normalised = normalise(activity);
  // On a still night the normalised spread is noise.
  final activityCounts =
      percentile(known, SleepConstants.normaliseHighPercentile) >
      SleepConstants.smartWakeMinSpread * percentile(known, 0.5);
  var recentKnown = 0, restless = 0;
  for (
    var m = minuteCount - SleepConstants.smartWakeRecentMinutes;
    m < minuteCount;
    m++
  ) {
    if (m < 0 || normalised[m] == null) continue;
    recentKnown++;
    if (moves[m]! > 0 ||
        activityCounts &&
            normalised[m]! >= SleepConstants.smartWakeRestlessActivity) {
      restless++;
    }
  }
  return recentKnown >= SleepConstants.smartWakeMinRecentKnown &&
      restless >= SleepConstants.smartWakeRestlessMinutes;
}
