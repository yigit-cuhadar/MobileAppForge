import 'package:flutter_test/flutter_test.dart';
import 'package:forge_sun/sun.dart';

/// Published times from timeanddate.com, local clock times turned to UTC.
void main() {
  void near(DateTime? actual, DateTime expected, {int seconds = 60}) {
    expect(actual, isNotNull);
    expect(
      actual!.difference(expected).inSeconds.abs(),
      lessThanOrEqualTo(seconds),
      reason: '$actual, published $expected',
    );
  }

  test('London at midsummer (BST, UTC+1)', () {
    final sun = SunDay.on(
      DateTime(2025, 6, 21),
      latitude: 51.5072,
      longitude: -0.1276,
      utcOffset: const Duration(hours: 1),
    );
    near(sun.sunrise, DateTime.utc(2025, 6, 21, 3, 43));
    near(sun.sunset, DateTime.utc(2025, 6, 21, 20, 21));
    near(sun.civilDawn, DateTime.utc(2025, 6, 21, 2, 55));
    near(sun.civilDusk, DateTime.utc(2025, 6, 21, 21, 9));
    expect(sun.polar, isNull);
  });

  test('Istanbul in December (UTC+3)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 6),
      latitude: 41.0138,
      longitude: 28.9497,
      utcOffset: const Duration(hours: 3),
    );
    near(sun.sunrise, DateTime.utc(2025, 12, 6, 5, 14));
    near(sun.sunset, DateTime.utc(2025, 12, 6, 14, 35));
    near(sun.civilDawn, DateTime.utc(2025, 12, 6, 4, 43));
    near(sun.civilDusk, DateTime.utc(2025, 12, 6, 15, 6));
  });

  test('Sydney at its midsummer, east of UTC (AEDT, UTC+11)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 21),
      latitude: -33.8688,
      longitude: 151.2093,
      utcOffset: const Duration(hours: 11),
    );
    // 05:40 and 20:05 local: the sunrise is on the 20th in UTC.
    near(sun.sunrise, DateTime.utc(2025, 12, 20, 18, 40));
    near(sun.sunset, DateTime.utc(2025, 12, 21, 9, 5));
    near(sun.civilDawn, DateTime.utc(2025, 12, 20, 18, 11));
    near(sun.civilDusk, DateTime.utc(2025, 12, 21, 9, 34));
  });

  test('Tromsø: polar night in December with a civil twilight (CET)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 21),
      latitude: 69.6496,
      longitude: 18.9560,
      utcOffset: const Duration(hours: 1),
    );
    expect(sun.polar, Polar.night);
    expect(sun.sunrise, isNull);
    expect(sun.sunset, isNull);
    near(sun.civilDawn, DateTime.utc(2025, 12, 21, 8, 31));
    near(sun.civilDusk, DateTime.utc(2025, 12, 21, 12, 53));
  });

  test('Tromsø: polar day at midsummer, twilight all night', () {
    final sun = SunDay.on(
      DateTime(2025, 6, 21),
      latitude: 69.6496,
      longitude: 18.9560,
      utcOffset: const Duration(hours: 2),
    );
    expect(sun.polar, Polar.day);
    expect(sun.sunrise, isNull);
    expect(sun.civilDusk, isNull);
  });

  test('Kiritimati, past the date line (UTC+14)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 6),
      latitude: 1.8721,
      longitude: -157.4278,
      utcOffset: const Duration(hours: 14),
    );
    // 06:19 and 18:20 on the 6th local: from the 5th to the 6th in UTC.
    // The published place is not given; within two minutes, a day off
    // would be a day out.
    near(sun.sunrise, DateTime.utc(2025, 12, 5, 16, 19), seconds: 120);
    near(sun.sunset, DateTime.utc(2025, 12, 6, 4, 20), seconds: 120);
    near(sun.civilDawn, DateTime.utc(2025, 12, 5, 15, 57), seconds: 120);
    near(sun.civilDusk, DateTime.utc(2025, 12, 6, 4, 43), seconds: 120);
  });

  test('Apia, past the date line (UTC+13)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 6),
      latitude: -13.8333,
      longitude: -171.7667,
      utcOffset: const Duration(hours: 13),
    );
    near(sun.sunrise, DateTime.utc(2025, 12, 5, 16, 50));
    near(sun.sunset, DateTime.utc(2025, 12, 6, 5, 45));
    near(sun.civilDawn, DateTime.utc(2025, 12, 5, 16, 27));
    near(sun.civilDusk, DateTime.utc(2025, 12, 6, 6, 8));
  });

  test('only the date of the given time counts', () {
    SunDay at(DateTime date) => SunDay.on(
      date,
      latitude: 41.0138,
      longitude: 28.9497,
      utcOffset: const Duration(hours: 3),
    );
    expect(at(DateTime(2025, 12, 6, 23, 59)), at(DateTime.utc(2025, 12, 6)));
  });
}
