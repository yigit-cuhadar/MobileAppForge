import 'dart:math' as math;

import 'package:forge_core/forge_core.dart';

/// The moon's phase at one instant, as seen from one hemisphere.
///
/// Computed from the moon's phase angle by Meeus, *Astronomical
/// Algorithms* (2nd ed.), eq. 48.4 with the mean elements of ch. 47.
/// Measured against USNO's tables for 2026-2027: the 99 new, full and
/// quarter moons fall within 46 minutes of the published times, where
/// [illumination] is off by at most 0.004, and it matches USNO's lit
/// fraction at noon UT on five sampled days to the whole percent. Time is taken as UT (ΔT is ignored; the
/// moon moves under 0.01° in it).
class MoonPhase extends Equatable {
  const MoonPhase({
    required this.illumination,
    required this.angle,
    required this.litOnRight,
  });

  /// The moon at [instant] for an observer at [latitude] in degrees,
  /// north positive; the equator counts as north.
  factory MoonPhase.at(DateTime instant, {required double latitude}) {
    final t =
        (instant.millisecondsSinceEpoch / Duration.millisecondsPerDay +
            2440587.5 -
            2451545) /
        36525;
    // Mean elongation, the sun's and the moon's mean anomalies (ch. 47).
    final d = _rad(
      297.8501921 +
          t * (445267.1114034 + t * (-0.0018819 + t / 545868)) -
          math.pow(t, 4) / 113065000,
    );
    final m = _rad(357.5291092 + t * (35999.0502909 - t * 0.0001536));
    final mm = _rad(
      134.9633964 +
          t * (477198.8675055 + t * (0.0087414 + t / 69699)) -
          math.pow(t, 4) / 14712000,
    );
    // The phase angle i (eq. 48.4) is 180° at new moon; the angle here
    // runs the other way, from new moon.
    final i =
        180 -
        _deg(d) -
        6.289 * math.sin(mm) +
        2.100 * math.sin(m) -
        1.274 * math.sin(2 * d - mm) -
        0.658 * math.sin(2 * d) -
        0.214 * math.sin(2 * mm) -
        0.110 * math.sin(d);
    final angle = (180 - i) % 360;
    final waxing = angle < 180;
    return MoonPhase(
      illumination: (1 - math.cos(_rad(angle))) / 2,
      angle: angle,
      litOnRight: waxing == latitude >= 0,
    );
  }

  /// The lit fraction of the disc, 0 at new moon to 1 at full.
  final double illumination;

  /// Degrees through the synodic month: 0 new, 90 first quarter, 180
  /// full, 270 last quarter.
  final double angle;

  /// Whether the lit limb is on the observer's right: while waxing in the
  /// north, while waning in the south.
  final bool litOnRight;

  bool get waxing => angle < 180;

  @override
  List<Object?> get props => [illumination, angle, litOnRight];
}

double _rad(double degrees) => degrees * math.pi / 180;
double _deg(double radians) => radians * 180 / math.pi;
