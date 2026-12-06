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

  /// How long a tap takes in a pattern. Android plays a tap as this much
  /// vibration, so every platform counts a tap as this long: a later event
  /// starts at the same time on iOS and on Android.
  static const tapLength = Duration(milliseconds: 20);

  /// From the start of the pattern.
  final Duration at;

  /// Strength, 0 to 1. An event at 0 plays nothing on every platform but
  /// still takes its time in the pattern.
  final double intensity;

  /// 0 is a dull, round feel, 1 a crisp one. Android has no sharpness and
  /// plays only [intensity].
  final double sharpness;

  /// Zero for a tap, otherwise at least 1 ms.
  final Duration duration;

  /// When this event stops taking time: after [tapLength] for a tap.
  Duration get end => at + (duration == Duration.zero ? tapLength : duration);

  @override
  List<Object> get props => [at, intensity, sharpness, duration];
}

/// A short custom haptic: [HapticEvent]s in time order that do not overlap.
class HapticPattern extends Equatable {
  /// Throws [ArgumentError] when [events] is empty, out of order or
  /// overlapping (a tap counts as [HapticEvent.tapLength] long), a strength
  /// is outside 0 to 1, or a duration is negative or under 1 ms but not
  /// zero.
  HapticPattern(List<HapticEvent> events) : events = List.unmodifiable(events) {
    if (events.isEmpty) throw ArgumentError('A pattern needs an event.');
    var free = Duration.zero;
    for (final e in events) {
      if (e.duration.isNegative ||
          (e.duration > Duration.zero &&
              e.duration < const Duration(milliseconds: 1))) {
        throw ArgumentError('A duration is zero or at least 1 ms.');
      }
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
  ///
  /// Throws [ArgumentError] when [length] is under 1 ms, or [from], [to] or
  /// [sharpness] is outside 0 to 1.
  factory HapticPattern.wave(
    Duration length, {
    double from = 0,
    double to = 1,
    double sharpness = 0.2,
  }) {
    if (!_unit(from) || !_unit(to)) {
      throw ArgumentError('From and to are 0 to 1.');
    }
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

  /// Until the last event ends; a tap at the end counts as
  /// [HapticEvent.tapLength].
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

  /// Every intensity times [strength], such as a sound's volume; at 0 the
  /// pattern plays nothing.
  ///
  /// Throws [ArgumentError] when [strength] is outside 0 to 1.
  HapticPattern scaled(double strength) {
    if (!_unit(strength)) throw ArgumentError('Strength is 0 to 1.');
    return HapticPattern([
      for (final e in events)
        HapticEvent(
          at: e.at,
          intensity: e.intensity * strength,
          sharpness: e.sharpness,
          duration: e.duration,
        ),
    ]);
  }

  /// This pattern for a device that cannot vary strength: each continuous
  /// vibration, or run of them back to back such as a wave, becomes one tap
  /// at its start; taps stay as they are, at their own times. Events of
  /// intensity 0 are left out, and so is an event that starts inside a tap
  /// made here. Null when nothing is left to play.
  HapticPattern? toTaps() {
    final taps = <HapticEvent>[];
    var free = Duration.zero;
    HapticEvent? run;
    for (final e in events) {
      final continues =
          run != null && e.duration > Duration.zero && e.at == run.end;
      run = e.duration > Duration.zero && e.intensity > 0 ? e : null;
      if (continues || e.intensity == 0 || e.at < free) continue;
      taps.add(
        HapticEvent(at: e.at, intensity: e.intensity, sharpness: e.sharpness),
      );
      free = taps.last.end;
    }
    return taps.isEmpty ? null : HapticPattern(taps);
  }

  @override
  List<Object> get props => [events];

  static bool _unit(double v) => v >= 0 && v <= 1;

  static int _min(int a, int b) => a < b ? a : b;
}
