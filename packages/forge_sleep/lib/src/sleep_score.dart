import 'package:forge_core/forge_core.dart';

import 'sleep_constants.dart';

/// What a night is scored against.
class SleepTargets extends Equatable {
  const SleepTargets({
    required this.goalMinutes,
    required this.bedTime,
    required this.wakeTime,
  });

  /// Sleep goal, minutes asleep a night.
  final int goalMinutes;

  /// Target bed time, minutes after local midnight.
  final int bedTime;

  /// Target wake time, minutes after local midnight.
  final int wakeTime;

  @override
  List<Object?> get props => [goalMinutes, bedTime, wakeTime];
}

/// A night's score, 0-100, and its parts in points
/// ([SleepConstants.scoreVersion]). A partial night has only duration and
/// regularity, rescaled to 100.
class SleepScore extends Equatable {
  const SleepScore({
    required this.total,
    required this.partial,
    required this.duration,
    required this.efficiency,
    required this.continuity,
    required this.latency,
    required this.regularity,
  });

  final int total;
  final bool partial;
  final double duration;
  final double? efficiency;
  final double? continuity;
  final double? latency;
  final double regularity;

  @override
  List<Object?> get props => [
    total,
    partial,
    duration,
    efficiency,
    continuity,
    latency,
    regularity,
  ];
}

/// Scores a night entered by hand. [bed] and [wake] are read as local
/// clock times: their own hour and minute fields.
SleepScore scoreManualNight(
  DateTime bed,
  DateTime wake,
  SleepTargets targets,
) => partialScore(
  minutes: wake.difference(bed).inSeconds / 60,
  bedClock: clockMinutes(bed),
  wakeClock: clockMinutes(wake),
  targets: targets,
);

/// Scores a measured night: tracked, or a watch's. A null
/// [minutesAwakeAfterOnset] or [latency] (no onset) scores zero on that
/// part.
SleepScore fullScore({
  required double minutesAsleep,
  required double efficiency,
  required double? minutesAwakeAfterOnset,
  required double? latency,
  required double bedClock,
  required double wakeClock,
  required SleepTargets targets,
}) {
  final duration = _durationPart(minutesAsleep, targets);
  final efficiencyPart = _linear(
    efficiency,
    SleepConstants.efficiencyFull,
    SleepConstants.efficiencyZero,
    SleepConstants.efficiencyPoints,
  );
  final continuity = minutesAwakeAfterOnset == null
      ? 0.0
      : _linear(
          minutesAwakeAfterOnset,
          SleepConstants.continuityFullMinutes,
          SleepConstants.continuityZeroMinutes,
          SleepConstants.continuityPoints,
        );
  final latencyPart = latency == null
      ? 0.0
      : _linear(
          latency,
          SleepConstants.latencyFullMinutes,
          SleepConstants.latencyZeroMinutes,
          SleepConstants.latencyPoints,
        );
  final regularity = _regularityPart(bedClock, wakeClock, targets);
  return SleepScore(
    total: (duration + efficiencyPart + continuity + latencyPart + regularity)
        .round(),
    partial: false,
    duration: duration,
    efficiency: efficiencyPart,
    continuity: continuity,
    latency: latencyPart,
    regularity: regularity,
  );
}

/// Scores a night known only by its times, on duration and regularity.
SleepScore partialScore({
  required double minutes,
  required double bedClock,
  required double wakeClock,
  required SleepTargets targets,
}) {
  final duration = _durationPart(minutes, targets);
  final regularity = _regularityPart(bedClock, wakeClock, targets);
  const points =
      SleepConstants.durationPoints + SleepConstants.regularityPoints;
  return SleepScore(
    total: ((duration + regularity) / points * 100).round(),
    partial: true,
    duration: duration,
    efficiency: null,
    continuity: null,
    latency: null,
    regularity: regularity,
  );
}

/// Minutes after midnight of [local]'s own clock fields.
double clockMinutes(DateTime local) =>
    local.hour * 60 +
    local.minute +
    local.second / 60 +
    local.millisecond / 60000;

/// Distance in minutes between two clock times on the 24-hour circle.
double clockDistance(double a, double b) {
  final d = (a - b).abs() % 1440;
  return d > 720 ? 1440 - d : d;
}

double _durationPart(double minutes, SleepTargets targets) => _linear(
  minutes,
  targets.goalMinutes.toDouble(),
  targets.goalMinutes * SleepConstants.durationZeroFraction,
  SleepConstants.durationPoints,
);

double _regularityPart(double bed, double wake, SleepTargets targets) {
  final distance =
      (clockDistance(bed, targets.bedTime.toDouble()) +
          clockDistance(wake, targets.wakeTime.toDouble())) /
      2;
  return _linear(
    distance,
    SleepConstants.regularityFullMinutes,
    SleepConstants.regularityZeroMinutes,
    SleepConstants.regularityPoints,
  );
}

/// [points] at [full], zero at [zero], linear between and clamped; [full]
/// may lie on either side of [zero].
double _linear(double x, double full, double zero, double points) =>
    ((x - zero) / (full - zero)).clamp(0.0, 1.0) * points;
