import 'package:forge_core/forge_core.dart';

/// What a [SleepSample] records. Apple's "core" sleep is [light].
enum SleepStage {
  awake,
  light,
  deep,
  rem,

  /// Asleep without a stage, as a phone or an older watch records it.
  asleep,

  /// In bed, asleep or not: iOS records it apart from the stages, so it
  /// overlaps them. Never sleep itself.
  inBed;

  bool get isSleep => this != awake && this != inBed;

  bool get isStaged => isSleep && this != asleep;
}

/// The app or device that wrote a sample, e.g. a watch's app or the phone.
final class SleepSource extends Equatable {
  const SleepSource(this.id, this.name);

  /// The bundle id (iOS) or package name (Android), stable across reads.
  final String id;

  /// The name to show: the app's or device's name on iOS, the package name
  /// on Android, where Health Connect gives no name.
  final String name;

  @override
  List<Object?> get props => [id, name];
}

/// One stretch of one [SleepStage] from one source.
final class SleepSample extends Equatable {
  const SleepSample({
    required this.source,
    required this.start,
    required this.end,
    required this.stage,
  });

  final SleepSource source;
  final DateTime start;
  final DateTime end;
  final SleepStage stage;

  Duration get duration => end.difference(start);

  @override
  List<Object?> get props => [source, start, end, stage];
}

/// The night ending on one wake day, from one source only, as `buildNight`
/// makes it.
final class SleepNight extends Equatable {
  const SleepNight({
    required this.source,
    required this.start,
    required this.end,
    required this.samples,
    required this.inBed,
  });

  final SleepSource source;

  /// The first sleep sample's start.
  final DateTime start;

  /// The last sleep's end.
  final DateTime end;

  /// The sleep from [start] to [end] and the time awake inside it, oldest
  /// first. Awake samples are cut to [start] and [end].
  final List<SleepSample> samples;

  /// The source's [SleepStage.inBed] samples that overlap the night, uncut.
  final List<SleepSample> inBed;

  /// The time in [stage] among [samples].
  Duration timeIn(SleepStage stage) => samples
      .where((s) => s.stage == stage)
      .fold(Duration.zero, (sum, s) => sum + s.duration);

  /// All sleep, staged or not.
  Duration get asleep => samples
      .where((s) => s.stage.isSleep)
      .fold(Duration.zero, (sum, s) => sum + s.duration);

  /// Light, deep and REM sleep.
  Duration get staged => samples
      .where((s) => s.stage.isStaged)
      .fold(Duration.zero, (sum, s) => sum + s.duration);

  @override
  List<Object?> get props => [source, start, end, samples, inBed];
}

/// What the health store measured in a time range, every value from all
/// sources. A value is null when the store has none, also without access.
final class SleepVitals extends Equatable {
  const SleepVitals({
    this.lowestHeartRate,
    this.averageHeartRate,
    this.hrvSdnn,
    this.hrvRmssd,
    this.respiratoryRate,
    this.oxygenSaturation,
    this.wristTemperatureCelsius,
  });

  /// Beats per minute.
  final int? lowestHeartRate;
  final int? averageHeartRate;

  /// Mean heart rate variability in milliseconds as SDNN, which HealthKit
  /// records (iOS). Not comparable with [hrvRmssd].
  final double? hrvSdnn;

  /// Mean heart rate variability in milliseconds as RMSSD, which Health
  /// Connect records (Android).
  final double? hrvRmssd;

  /// Mean breaths per minute.
  final double? respiratoryRate;

  /// Mean blood oxygen saturation in percent, 0 to 100.
  final double? oxygenSaturation;

  /// Mean wrist temperature during sleep in degrees Celsius, as an absolute
  /// value: HealthKit stores the measured temperature, not the deviation
  /// from the baseline that the Health app shows. iOS 16+ with an Apple
  /// Watch that measures it; null on Android.
  final double? wristTemperatureCelsius;

  bool get isEmpty => props.every((value) => value == null);

  @override
  List<Object?> get props => [
    lowestHeartRate,
    averageHeartRate,
    hrvSdnn,
    hrvRmssd,
    respiratoryRate,
    oxygenSaturation,
    wristTemperatureCelsius,
  ];
}
