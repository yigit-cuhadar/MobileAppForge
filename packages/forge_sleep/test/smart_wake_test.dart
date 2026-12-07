import 'package:forge_sleep/forge_sleep.dart';
import 'package:test/test.dart';

import 'night_builder.dart';

// 2026-12-05T23:00+03:00, the builder's default start.
final _start = DateTime.utc(2026, 12, 5, 20);

DateTime _at(num minutes) =>
    _start.add(Duration(seconds: (minutes * 60).round()));

/// Seven hours: restless 0-14 and 200-214, quiet otherwise, plus [blocks].
List<double?> _night([List<(int, int, double?)> blocks = const []]) =>
    minutes(420, [(0, 14, 20.0), (200, 214, 20.0), ...blocks]);

/// Whether an alarm at minute 420 with a 30-minute window rings at [now]
/// (minutes from the start), with every epoch of [night] written.
bool _wake(
  List<double?> night,
  num now, {
  Map<int, int> moves = const {},
  num alarmAt = 420,
  int window = 30,
}) => smartWakeNow(
  NightLog.parse(nightText(night, moves: moves, end: false)),
  now: _at(now),
  alarmAt: _at(alarmAt),
  window: Duration(minutes: window),
);

void main() {
  test('stays silent while the latest minutes are deep-quiet', () {
    expect(_wake(_night(), 400), isFalse);
  });

  test('rings once two of the latest five minutes are restless', () {
    final night = _night([(395, 396, 20.0)]);
    expect(_wake(night, 396), isFalse);
    expect(_wake(night, 397), isTrue);
  });

  test('a move alone makes a minute restless', () {
    expect(_wake(_night(), 397, moves: {395: 1, 396: 1}), isTrue);
  });

  test('high activity alone makes a minute restless', () {
    expect(
      _wake(_night([(395, 396, 20.0)]), 397, moves: {395: 0, 396: 0}),
      isTrue,
    );
  });

  test('the window opens at its start, inclusive', () {
    final night = _night([(387, 388, 20.0)]);
    expect(_wake(night, 389.9), isFalse);
    expect(_wake(night, 390), isTrue);
  });

  test('never rings at or after the set time', () {
    final night = _night([(417, 418, 20.0)]);
    expect(_wake(night, 419), isTrue);
    expect(_wake(night, 420), isFalse);
    expect(_wake(night, 425), isFalse);
  });

  test('judges only the epochs before now', () {
    expect(_wake(_night([(400, 401, 20.0)]), 395), isFalse);
  });

  test('a gap over most of the latest minutes keeps it silent', () {
    expect(_wake(_night([(393, 396, null), (397, 398, 20.0)]), 399), isFalse);
    expect(_wake(_night([(394, 395, null), (397, 398, 20.0)]), 399), isTrue);
  });

  // Activity wanders a little with no move: normalised, the wander alone
  // would reach the restless level.
  final still = [
    for (var m = 0; m < 420; m++) m >= 385 ? 0.012 : 0.010 + (m % 3) / 1000,
  ];

  test('a still night does not ring on noise', () {
    expect(_wake(still, 390), isFalse);
    expect(_wake(still, 400), isFalse);
    expect(_wake(still, 419), isFalse);
  });

  test('a still night still rings on moves', () {
    expect(_wake(still, 397, moves: {395: 1, 396: 1}), isTrue);
  });

  test('too short a night so far keeps it silent', () {
    final night = minutes(40, [(0, 14, 20.0), (20, 21, 20.0)]);
    expect(_wake(night, 22, alarmAt: 25), isFalse);
  });
}
