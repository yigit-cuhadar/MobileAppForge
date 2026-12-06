import 'dart:math' as math;

import 'package:forge_core/forge_core.dart';

/// A day the sun stays up ([day]) or down ([night]) from one midnight to
/// the next, so it neither rises nor sets.
enum Polar { day, night }

/// The sun on one date at one place, as UTC instants: sunrise and sunset
/// (the upper limb on the horizon, with refraction), and civil dawn and
/// dusk (the centre 6° below it).
///
/// In [Polar] day or night there is no sunrise or sunset. Civil dawn and
/// dusk are null on their own where the sun never reaches 6° below the
/// horizon (twilight all night) or never comes above it.
class SunDay extends Equatable {
  const SunDay({
    this.sunrise,
    this.sunset,
    this.civilDawn,
    this.civilDusk,
    this.polar,
  });

  /// The sun on [date]'s year, month and day (its time and zone are
  /// ignored) at [latitude] and [longitude] in degrees, north and east
  /// positive, where clocks are [utcOffset] ahead of UTC on that date, by
  /// NOAA's solar calculator: the day around the solar noon nearest that
  /// date's local noon, so places past the date line (UTC+13, UTC+14)
  /// get their own day.
  factory SunDay.on(
    DateTime date, {
    required double latitude,
    required double longitude,
    required Duration utcOffset,
  }) {
    final localNoon = DateTime.utc(
      date.year,
      date.month,
      date.day,
      12,
    ).subtract(utcOffset);
    late DateTime midnight, noon;
    for (final shift in const [-1, 0, 1]) {
      final day = DateTime.utc(date.year, date.month, date.day + shift);
      final candidate = _noon(day, longitude);
      if (shift == -1 ||
          candidate.difference(localNoon).abs() <
              noon.difference(localNoon).abs()) {
        midnight = day;
        noon = candidate;
      }
    }
    final position = _position(_julian(noon));
    final horizon = _hourAngle(latitude, position.declination, _sunriseZenith);
    if (horizon.isNaN) {
      // Above or below the horizon all day: by the sign of the noon
      // altitude's cosine term.
      return SunDay(
        polar: _cosHourAngle(latitude, position.declination, _sunriseZenith) > 1
            ? Polar.night
            : Polar.day,
        civilDawn: _event(midnight, noon, latitude, longitude, _civil, true),
        civilDusk: _event(midnight, noon, latitude, longitude, _civil, false),
      );
    }
    return SunDay(
      sunrise: _event(
        midnight,
        noon,
        latitude,
        longitude,
        _sunriseZenith,
        true,
      ),
      sunset: _event(
        midnight,
        noon,
        latitude,
        longitude,
        _sunriseZenith,
        false,
      ),
      civilDawn: _event(midnight, noon, latitude, longitude, _civil, true),
      civilDusk: _event(midnight, noon, latitude, longitude, _civil, false),
    );
  }

  final DateTime? sunrise;
  final DateTime? sunset;
  final DateTime? civilDawn;
  final DateTime? civilDusk;
  final Polar? polar;

  @override
  List<Object?> get props => [sunrise, sunset, civilDawn, civilDusk, polar];
}

/// The sun's centre at the horizon, lowered by refraction and its radius.
const _sunriseZenith = 90.833;
const _civil = 96.0;

double _rad(double degrees) => degrees * math.pi / 180;
double _deg(double radians) => radians * 180 / math.pi;

double _julian(DateTime utc) =>
    utc.millisecondsSinceEpoch / Duration.millisecondsPerDay + 2440587.5;

DateTime _minutesAfter(DateTime midnight, double minutes) =>
    midnight.add(Duration(milliseconds: (minutes * 60000).round()));

/// The sun's declination (degrees) and the equation of time (minutes) at
/// Julian day [jd], from NOAA's solar calculator.
({double declination, double equationOfTime}) _position(double jd) {
  final t = (jd - 2451545) / 36525;
  final meanLongitude = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360;
  final meanAnomaly = 357.52911 + t * (35999.05029 - 0.0001537 * t);
  final eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t);
  final m = _rad(meanAnomaly);
  final centre =
      math.sin(m) * (1.914602 - t * (0.004817 + 0.000014 * t)) +
      math.sin(2 * m) * (0.019993 - 0.000101 * t) +
      math.sin(3 * m) * 0.000289;
  final omega = _rad(125.04 - 1934.136 * t);
  final apparentLongitude =
      meanLongitude + centre - 0.00569 - 0.00478 * math.sin(omega);
  final meanObliquity =
      23 +
      (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60;
  final obliquity = _rad(meanObliquity + 0.00256 * math.cos(omega));
  final declination = _deg(
    math.asin(math.sin(obliquity) * math.sin(_rad(apparentLongitude))),
  );
  final y = math.pow(math.tan(obliquity / 2), 2).toDouble();
  final l = _rad(meanLongitude);
  final equationOfTime =
      4 *
      _deg(
        y * math.sin(2 * l) -
            2 * eccentricity * math.sin(m) +
            4 * eccentricity * y * math.sin(m) * math.cos(2 * l) -
            0.5 * y * y * math.sin(4 * l) -
            1.25 * eccentricity * eccentricity * math.sin(2 * m),
      );
  return (declination: declination, equationOfTime: equationOfTime);
}

double _cosHourAngle(double latitude, double declination, double zenith) {
  final lat = _rad(latitude);
  final dec = _rad(declination);
  return math.cos(_rad(zenith)) / (math.cos(lat) * math.cos(dec)) -
      math.tan(lat) * math.tan(dec);
}

/// Degrees; NaN when the sun never reaches [zenith] that day.
double _hourAngle(double latitude, double declination, double zenith) =>
    _deg(math.acos(_cosHourAngle(latitude, declination, zenith)));

/// Solar noon on [midnight]'s UTC date at [longitude], refined twice.
DateTime _noon(DateTime midnight, double longitude) {
  var noon = _minutesAfter(midnight, 720 - 4 * longitude);
  for (var i = 0; i < 2; i++) {
    final position = _position(_julian(noon));
    noon = _minutesAfter(
      midnight,
      720 - 4 * longitude - position.equationOfTime,
    );
  }
  return noon;
}

/// The morning ([rising]) or evening crossing of [zenith], computed again
/// at its own time until it settles; null when the sun does not reach it.
DateTime? _event(
  DateTime midnight,
  DateTime noon,
  double latitude,
  double longitude,
  double zenith,
  bool rising,
) {
  DateTime? at;
  var time = noon;
  for (var i = 0; i < 3; i++) {
    final position = _position(_julian(time));
    final angle = _hourAngle(latitude, position.declination, zenith);
    if (angle.isNaN) return at;
    final minutes =
        720 -
        4 * (longitude + (rising ? angle : -angle)) -
        position.equationOfTime;
    time = at = _minutesAfter(midnight, minutes);
  }
  return at;
}
