import 'dart:math' as math;

import 'package:forge_core/forge_core.dart';

import 'night_log.dart';
import 'sleep_constants.dart';
import 'sleep_score.dart';

enum SleepStage { awake, light, deep, unknown }

/// One stretch of the night's timeline, in UTC.
class StageSegment extends Equatable {
  const StageSegment(this.start, this.end, this.stage);

  final DateTime start;
  final DateTime end;
  final SleepStage stage;

  @override
  List<Object?> get props => [start, end, stage];
}

/// What a night with movement signal reports. Minutes count only known
/// minutes (both epochs present).
class SleepMetrics extends Equatable {
  const SleepMetrics({
    required this.onset,
    required this.finalWake,
    required this.latencyMinutes,
    required this.minutesAwakeAfterOnset,
    required this.awakenings,
    required this.efficiency,
    required this.awakeMinutes,
    required this.lightMinutes,
    required this.deepMinutes,
  });

  /// Null, with [finalWake] and [latencyMinutes], when nobody fell asleep.
  final DateTime? onset;
  final DateTime? finalWake;
  final int? latencyMinutes;
  final int minutesAwakeAfterOnset;
  final int awakenings;

  /// Minutes asleep over known minutes in bed, 0-1.
  final double efficiency;

  /// Every awake minute in bed, before onset and after final wake included.
  final int awakeMinutes;
  final int lightMinutes;
  final int deepMinutes;

  int get minutesAsleep => lightMinutes + deepMinutes;

  @override
  List<Object?> get props => [
    onset,
    finalWake,
    latencyMinutes,
    minutesAwakeAfterOnset,
    awakenings,
    efficiency,
    awakeMinutes,
    lightMinutes,
    deepMinutes,
  ];
}

class NightAnalysis extends Equatable {
  const NightAnalysis({
    required this.start,
    required this.end,
    required this.offset,
    required this.wakeOffset,
    required this.day,
    required this.lowSignal,
    required this.interrupted,
    required this.timeline,
    required this.metrics,
    required this.score,
  });

  /// Session start and end, in UTC.
  final DateTime start;
  final DateTime end;

  /// The UTC offsets of the bed side (the start) and of the wake side;
  /// local clock times are UTC plus them.
  final Duration offset;
  final Duration wakeOffset;

  /// The local date the night belongs to, as a UTC midnight.
  final DateTime day;

  /// The phone was not on the mattress: no stages, no [metrics].
  final bool lowSignal;
  final bool interrupted;
  final List<StageSegment> timeline;
  final SleepMetrics? metrics;
  final SleepScore score;

  @override
  List<Object?> get props => [
    start,
    end,
    offset,
    wakeOffset,
    day,
    lowSignal,
    interrupted,
    timeline,
    metrics,
    score,
  ];
}

/// Stages, metrics and score of one night.
NightAnalysis analyseNight(NightLog log, SleepTargets targets) {
  final epochCount =
      log.end?.i ?? (log.epochs.isEmpty ? 0 : log.epochs.last.i + 1);
  final start = log.startedAt;
  final end = start.add(Duration(seconds: epochCount * NightLog.epochSeconds));
  final byIndex = {for (final e in log.epochs) e.i: e};
  final minuteCount = (epochCount + 1) ~/ 2;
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

  final bedClock = clockMinutes(start.add(log.offset));
  double wakeClock(DateTime utc) => clockMinutes(utc.add(log.wakeOffset));
  DateTime dayOf(DateTime utc) {
    final l = utc.add(log.wakeOffset);
    return DateTime.utc(l.year, l.month, l.day);
  }

  if (isLowSignal(known, moves)) {
    return NightAnalysis(
      start: start,
      end: end,
      offset: log.offset,
      wakeOffset: log.wakeOffset,
      day: dayOf(end),
      lowSignal: true,
      interrupted: log.interrupted,
      timeline: [
        if (end.isAfter(start)) StageSegment(start, end, SleepStage.unknown),
      ],
      metrics: null,
      score: partialScore(
        minutes: end.difference(start).inSeconds / 60,
        bedClock: bedClock,
        wakeClock: wakeClock(end),
        targets: targets,
      ),
    );
  }

  final stages = stageMinutes(activity, moves);
  final onsetMinute = stages.indexWhere(
    (s) => s == SleepStage.light || s == SleepStage.deep,
  );
  final hasOnset = onsetMinute >= 0;
  final lastSleep = stages.lastIndexWhere(
    (s) => s == SleepStage.light || s == SleepStage.deep,
  );
  var awake = 0, light = 0, deep = 0, awakeAfterOnset = 0, awakenings = 0;
  var run = 0;
  for (var m = 0; m < minuteCount; m++) {
    final inSleep = hasOnset && m >= onsetMinute && m <= lastSleep;
    switch (stages[m]) {
      case SleepStage.awake:
        awake++;
        if (inSleep) {
          awakeAfterOnset++;
          run++;
          continue;
        }
      case SleepStage.light:
        light++;
      case SleepStage.deep:
        deep++;
      case SleepStage.unknown:
    }
    if (run >= SleepConstants.awakeningMinMinutes) awakenings++;
    run = 0;
  }
  final asleep = light + deep;
  final efficiency = known.isEmpty ? 0.0 : asleep / known.length;
  final onset = hasOnset ? start.add(Duration(minutes: onsetMinute)) : null;
  final finalWake = hasOnset
      ? start.add(Duration(minutes: lastSleep + 1))
      : null;
  return NightAnalysis(
    start: start,
    end: end,
    offset: log.offset,
    wakeOffset: log.wakeOffset,
    day: dayOf(finalWake ?? end),
    lowSignal: false,
    interrupted: log.interrupted,
    timeline: _timeline(stages, start, end),
    metrics: SleepMetrics(
      onset: onset,
      finalWake: finalWake,
      latencyMinutes: hasOnset ? onsetMinute : null,
      minutesAwakeAfterOnset: awakeAfterOnset,
      awakenings: awakenings,
      efficiency: efficiency,
      awakeMinutes: awake,
      lightMinutes: light,
      deepMinutes: deep,
    ),
    score: fullScore(
      minutesAsleep: asleep.toDouble(),
      efficiency: efficiency,
      minutesAwakeAfterOnset: hasOnset ? awakeAfterOnset.toDouble() : null,
      latency: hasOnset ? onsetMinute.toDouble() : null,
      bedClock: bedClock,
      wakeClock: wakeClock(finalWake ?? end),
      targets: targets,
    ),
  );
}

/// Whether minutes with these sorted known activities and these moves carry
/// almost no movement signal.
bool isLowSignal(List<double> sortedKnown, List<int?> moves) {
  final moveMinutes = moves.where((m) => m != null && m > 0).length;
  final hours = sortedKnown.length / 60;
  final rate = hours == 0 ? 0.0 : moveMinutes / hours;
  return rate < SleepConstants.lowSignalMoveMinutesPerHour &&
      percentile(sortedKnown, SleepConstants.normaliseHighPercentile) <=
          SleepConstants.lowSignalSpread * percentile(sortedKnown, 0.5);
}

/// The stage of every minute (null activity: unknown) of a night with
/// movement signal. Sleep before onset and after final wake is awake; onset
/// needs unbroken sleep, so movements do not count toward it.
List<SleepStage> stageMinutes(List<double?> activity, List<int?> moves) {
  final count = activity.length;
  final scores = coleKripke(normalise(activity));
  final wake = [for (final d in scores) d == null ? null : d >= 1];
  final asleep = [for (final w in wake) w == null ? null : !w];
  final movement = List.filled(count, false);
  for (var m = 0; m < count; m++) {
    if (wake[m] != true) continue;
    var e = m;
    while (e + 1 < count && wake[e + 1] == true) {
      e++;
    }
    if (e - m + 1 <= SleepConstants.movementMaxMinutes &&
        m > 0 &&
        e + 1 < count &&
        wake[m - 1] == false &&
        wake[e + 1] == false) {
      for (var k = m; k <= e; k++) {
        asleep[k] = true;
        movement[k] = true;
      }
    }
    m = e;
  }

  final stages = [
    for (final a in asleep) a == null ? SleepStage.unknown : SleepStage.awake,
  ];
  final onset = _firstRun(
    count,
    (m) => wake[m] == false,
    SleepConstants.onsetMinutes,
  );
  if (onset == null) return stages;
  final lastSleep = asleep.lastIndexOf(true);
  for (var m = onset; m <= lastSleep; m++) {
    if (asleep[m] == true) stages[m] = SleepStage.light;
  }

  final sorted = activity.whereType<double>().toList()..sort();
  final quietBelow = percentile(sorted, SleepConstants.deepActivityPercentile);
  bool quiet(int m) =>
      stages[m] == SleepStage.light &&
      !movement[m] &&
      activity[m]! < quietBelow &&
      moves[m] == 0;
  for (var a = 0; a < count; a++) {
    if (!quiet(a)) continue;
    var b = a;
    while (b + 1 < count && quiet(b + 1)) {
      b++;
    }
    // The run starts once the minutes before it are clear of moves.
    var s = a;
    for (var k = a - SleepConstants.deepClearMinutes; k < a; k++) {
      if (k >= 0 && (moves[k] ?? 0) > 0) {
        s = k + SleepConstants.deepClearMinutes + 1;
      }
    }
    if (b - s + 1 >= SleepConstants.deepMinMinutes) {
      for (var k = s; k <= b; k++) {
        stages[k] = SleepStage.deep;
      }
    }
    a = b;
  }

  for (var a = 1; a < count; a++) {
    if (stages[a] != SleepStage.light || stages[a - 1] != SleepStage.deep) {
      continue;
    }
    var b = a;
    while (b + 1 < count && stages[b + 1] == SleepStage.light) {
      b++;
    }
    if (b - a + 1 < SleepConstants.deepBridgeMaxMinutes &&
        b + 1 < count &&
        stages[b + 1] == SleepStage.deep) {
      for (var k = a; k <= b; k++) {
        stages[k] = SleepStage.deep;
      }
    }
    a = b;
  }
  return stages;
}

int? _firstRun(int count, bool Function(int) test, int length) {
  var run = 0;
  for (var m = 0; m < count; m++) {
    run = test(m) ? run + 1 : 0;
    if (run == length) return m - length + 1;
  }
  return null;
}

/// Each known activity scaled so the night's median is 0 and its 95th
/// percentile 1, clamped to 0-1.
List<double?> normalise(List<double?> activity) {
  final sorted = activity.whereType<double>().toList()..sort();
  final median = percentile(sorted, 0.5);
  final high = percentile(sorted, SleepConstants.normaliseHighPercentile);
  return [
    for (final a in activity)
      a == null
          ? null
          : high == median
          ? 0.0
          : ((a - median) / (high - median)).clamp(0.0, 1.0),
  ];
}

/// The Cole-Kripke sum of every known minute; unknown and out-of-range
/// neighbours count as 0.
List<double?> coleKripke(List<double?> n) {
  const weights = SleepConstants.coleKripkeWeights;
  return [
    for (var m = 0; m < n.length; m++)
      if (n[m] == null)
        null
      else
        SleepConstants.coleKripkeScale *
            [
              for (var k = 0; k < weights.length; k++)
                weights[k] * _at(n, m + k - SleepConstants.coleKripkeLead),
            ].reduce((a, b) => a + b),
  ];
}

double _at(List<double?> n, int m) => m < 0 || m >= n.length ? 0 : n[m] ?? 0;

/// Linear interpolation between closest ranks of [sorted]; 0 when empty.
double percentile(List<double> sorted, double p) {
  if (sorted.isEmpty) return 0;
  final pos = p * (sorted.length - 1);
  final lo = pos.floor();
  final hi = math.min(lo + 1, sorted.length - 1);
  return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
}

List<StageSegment> _timeline(
  List<SleepStage> stages,
  DateTime start,
  DateTime end,
) {
  final segments = <StageSegment>[];
  for (var m = 0; m < stages.length; m++) {
    var e = m;
    while (e + 1 < stages.length && stages[e + 1] == stages[m]) {
      e++;
    }
    final to = start.add(Duration(minutes: e + 1));
    segments.add(
      StageSegment(
        start.add(Duration(minutes: m)),
        to.isAfter(end) ? end : to,
        stages[m],
      ),
    );
    m = e;
  }
  return segments;
}
