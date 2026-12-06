import 'package:flutter_test/flutter_test.dart';
import 'package:forge_sun/sun.dart';

/// Published values from the US Naval Observatory's API
/// (aa.usno.navy.mil/api): phase times from `moon/phases/year`, lit
/// fractions from `rstt/oneday` (at noon UT with tz=0).
void main() {
  // The moon gains about 12.2° a day on the sun: 3 hours is about 1.5°.
  const threeHours = 1.5;

  double offset(double angle, double target) =>
      ((angle - target + 540) % 360 - 180).abs();

  group('new and full moons within three hours of USNO', () {
    final newMoons = [
      DateTime.utc(2026, 1, 18, 19, 52),
      DateTime.utc(2026, 2, 17, 12, 1),
      DateTime.utc(2026, 6, 15, 2, 54),
      DateTime.utc(2027, 1, 7, 20, 24),
      DateTime.utc(2027, 7, 4, 3, 2),
      DateTime.utc(2027, 12, 27, 20, 12),
    ];
    final fullMoons = [
      DateTime.utc(2026, 1, 3, 10, 3),
      DateTime.utc(2026, 3, 3, 11, 38),
      DateTime.utc(2026, 5, 31, 8, 45),
      DateTime.utc(2027, 1, 22, 12, 17),
      DateTime.utc(2027, 6, 19, 0, 44),
      DateTime.utc(2027, 12, 13, 16, 9),
    ];
    for (final at in newMoons) {
      test('new $at', () {
        final moon = MoonPhase.at(at, latitude: 51.5);
        expect(offset(moon.angle, 0), lessThan(threeHours));
        expect(moon.illumination, lessThan(0.001));
      });
    }
    for (final at in fullMoons) {
      test('full $at', () {
        final moon = MoonPhase.at(at, latitude: 51.5);
        expect(offset(moon.angle, 180), lessThan(threeHours));
        expect(moon.illumination, greaterThan(0.999));
      });
    }
  });

  test('lit fraction within 0.02 of USNO', () {
    const published = {
      '2026-01-07': 0.80,
      '2026-03-14': 0.22,
      '2026-05-27': 0.87,
      '2026-08-20': 0.54,
      '2027-02-03': 0.09,
    };
    published.forEach((date, fraction) {
      final moon = MoonPhase.at(
        DateTime.parse('${date}T12:00:00Z'),
        latitude: 51.5,
      );
      expect(moon.illumination, closeTo(fraction, 0.02), reason: date);
    });
  });

  test('waxing between new and full, waning after', () {
    // USNO: waxing gibbous on 2026-05-27 and 2026-08-20, waning gibbous
    // on 2026-01-07, waning crescent on 2026-03-14.
    expect(
      MoonPhase.at(DateTime.utc(2026, 5, 27, 12), latitude: 0).waxing,
      isTrue,
    );
    expect(
      MoonPhase.at(DateTime.utc(2026, 8, 20, 12), latitude: 0).waxing,
      isTrue,
    );
    expect(
      MoonPhase.at(DateTime.utc(2026, 1, 7, 12), latitude: 0).waxing,
      isFalse,
    );
    expect(
      MoonPhase.at(DateTime.utc(2026, 3, 14, 12), latitude: 0).waxing,
      isFalse,
    );
  });

  test('the lit limb swaps sides between the hemispheres', () {
    final waxing = DateTime.utc(2026, 5, 27, 12);
    final waning = DateTime.utc(2026, 3, 14, 12);
    expect(MoonPhase.at(waxing, latitude: 51.5).litOnRight, isTrue);
    expect(MoonPhase.at(waxing, latitude: -33.9).litOnRight, isFalse);
    expect(MoonPhase.at(waning, latitude: 51.5).litOnRight, isFalse);
    expect(MoonPhase.at(waning, latitude: -33.9).litOnRight, isTrue);
  });
}
