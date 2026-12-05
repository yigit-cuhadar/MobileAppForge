import 'package:forge_sleep/forge_sleep.dart';
import 'package:test/test.dart';

void main() {
  final today = DateTime.utc(2026, 12, 20);

  test('sums the shortfall of the 14 days ending today', () {
    final nights = {
      DateTime.utc(2026, 12, 20): 420, // 60 short
      DateTime.utc(2026, 12, 7): 400, // 13 days ago: 80 short
      DateTime.utc(2026, 12, 6): 300, // 14 days ago: left out
      DateTime.utc(2026, 12, 15): 540, // 60 over
      DateTime.utc(2026, 12, 21): 0, // after today: left out
    };
    expect(sleepDebt(nights, 480, today), 80);
  });

  test('reads only the date of a day', () {
    expect(sleepDebt({DateTime(2026, 12, 20, 23, 59): 470}, 480, today), 10);
  });

  test('is never below zero', () {
    expect(sleepDebt({DateTime.utc(2026, 12, 19): 600}, 480, today), 0);
    expect(sleepDebt({}, 480, today), 0);
  });
}
