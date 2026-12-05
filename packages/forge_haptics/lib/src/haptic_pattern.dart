import 'package:forge_core/forge_core.dart';

/// One moment of a [HapticPattern]: a tap when [duration] is zero, a
/// continuous vibration otherwise.
class HapticEvent extends Equatable {
  const HapticEvent({
    required this.at,
    required this.intensity,
    required this.sharpness,
    this.duration = Duration.zero,
  });

  /// From the start of the pattern.
  final Duration at;

  /// Strength, 0 to 1.
  final double intensity;

  /// 0 is a dull, round feel, 1 a crisp one. Android has no sharpness and
  /// plays only [intensity].
  final double sharpness;

  final Duration duration;

  Duration get end => at + duration;

  @override
  List<Object> get props => [at, intensity, sharpness, duration];
}

/// A short custom haptic: [HapticEvent]s in time order that do not overlap.
class HapticPattern extends Equatable {
  /// Throws [ArgumentError] when [events] is empty, out of order or
  /// overlapping, or a strength is outside 0 to 1.
  HapticPattern(List<HapticEvent> events) : events = List.unmodifiable(events) {
    if (events.isEmpty) throw ArgumentError('A pattern needs an event.');
    var free = Duration.zero;
    for (final e in events) {
      if (e.at < free) {
        throw ArgumentError('Events must be in order and not overlap.');
      }
      if (!_unit(e.intensity) || !_unit(e.sharpness)) {
        throw ArgumentError('Intensity and sharpness are 0 to 1.');
      }
      free = e.end;
    }
  }

  /// A sharp continuous buzz at full strength.
  factory HapticPattern.buzz(Duration length) => HapticPattern([
    HapticEvent(
      at: Duration.zero,
      intensity: 1,
      sharpness: 1,
      duration: length,
    ),
  ]);

  /// A soft continuous vibration whose strength glides from [from] to [to]
  /// over [length]: rising by default, falling with `from: 1, to: 0`.
  ///
  /// Played as back-to-back steps of [waveStep], each at the strength
  /// halfway through it.
  factory HapticPattern.wave(
    Duration length, {
    double from = 0,
    double to = 1,
    double sharpness = 0.2,
  }) {
    final total = length.inMilliseconds;
    final step = waveStep.inMilliseconds;
    return HapticPattern([
      for (var start = 0; start < total; start += step)
        HapticEvent(
          at: Duration(milliseconds: start),
          intensity:
              from +
              (to - from) * (start + _min(step, total - start) / 2) / total,
          sharpness: sharpness,
          duration: Duration(milliseconds: _min(step, total - start)),
        ),
    ]);
  }

  /// The step of [HapticPattern.wave]: the shortest step Android
  /// guarantees, and short enough to feel smooth.
  static const waveStep = Duration(milliseconds: 20);

  final List<HapticEvent> events;

  /// Until the last event ends.
  Duration get length => events.last.end;

  /// This pattern, then [next] as soon as this one ends.
  HapticPattern then(HapticPattern next) => HapticPattern([
    ...events,
    for (final e in next.events)
      HapticEvent(
        at: length + e.at,
        intensity: e.intensity,
        sharpness: e.sharpness,
        duration: e.duration,
      ),
  ]);

  /// Every intensity times [strength] (0 to 1), such as a sound's volume.
  HapticPattern scaled(double strength) => HapticPattern([
    for (final e in events)
      HapticEvent(
        at: e.at,
        intensity: e.intensity * strength,
        sharpness: e.sharpness,
        duration: e.duration,
      ),
  ]);

  @override
  List<Object> get props => [events];

  static bool _unit(double v) => v >= 0 && v <= 1;

  static int _min(int a, int b) => a < b ? a : b;
}
