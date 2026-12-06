import 'package:flutter_test/flutter_test.dart';
import 'package:forge_sun/sun.dart';

/// Published times from timeanddate.com, local clock times turned to UTC.
void main() {
  void near(DateTime? actual, DateTime expected) {
    expect(actual, isNotNull);
    expect(
      actual!.difference(expected).inSeconds.abs(),
      lessThanOrEqualTo(60),
      reason: '$actual, published $expected',
    );
  }

  test('London at midsummer (BST, UTC+1)', () {
    final sun = SunDay.on(
      DateTime(2025, 6, 21),
      latitude: 51.5072,
      longitude: -0.1276,
    );
    near(sun.sunrise, DateTime.utc(2025, 6, 21, 3, 43));
    near(sun.sunset, DateTime.utc(2025, 6, 21, 20, 21));
    near(sun.civilDawn, DateTime.utc(2025, 6, 21, 2, 55));
    near(sun.civilDusk, DateTime.utc(2025, 6, 21, 21, 9));
    expect(sun.polar, isNull);
    expect(sun.dayLength.inMinutes, closeTo(16 * 60 + 38, 1));
  });

  test('Istanbul in December (UTC+3)', () {
    final sun = SunDay.on(
      DateTime(2025, 12, 6),
      latitude: 41.0138,
      longitude: 28.9497,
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
    );
    expect(sun.polar, Polar.night);
    expect(sun.sunrise, isNull);
    expect(sun.sunset, isNull);
    expect(sun.dayLength, Duration.zero);
    near(sun.civilDawn, DateTime.utc(2025, 12, 21, 8, 31));
    near(sun.civilDusk, DateTime.utc(2025, 12, 21, 12, 53));
  });

  test('Tromsø: polar day at midsummer, twilight all night', () {
    final sun = SunDay.on(
      DateTime(2025, 6, 21),
      latitude: 69.6496,
      longitude: 18.9560,
    );
    expect(sun.polar, Polar.day);
    expect(sun.sunrise, isNull);
    expect(sun.civilDusk, isNull);
    expect(sun.dayLength, const Duration(days: 1));
  });

  test('only the date of the given time counts', () {
    SunDay at(DateTime date) =>
        SunDay.on(date, latitude: 41.0138, longitude: 28.9497);
    expect(at(DateTime(2025, 12, 6, 23, 59)), at(DateTime.utc(2025, 12, 6)));
  });
}
