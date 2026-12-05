import 'package:forge_sleep/src/sleep_score.dart';
import 'package:test/test.dart';

const _targets = SleepTargets(goalMinutes: 480, bedTime: 1380, wakeTime: 420);

/// A night perfect but for the part a test changes.
SleepScore _full({
  double asleep = 480,
  double efficiency = 0.95,
  double? awakeAfterOnset = 0,
  double? latency = 10,
  double bed = 1380,
  double wake = 420,
}) => fullScore(
  minutesAsleep: asleep,
  efficiency: efficiency,
  minutesAwakeAfterOnset: awakeAfterOnset,
  latency: latency,
  bedClock: bed,
  wakeClock: wake,
  targets: _targets,
);

void main() {
  test('a perfect night scores 100', () {
    expect(
      _full(),
      const SleepScore(
        total: 100,
        partial: false,
        duration: 40,
        efficiency: 20,
        continuity: 15,
        latency: 10,
        regularity: 15,
      ),
    );
  });

  test('duration: full at the goal, zero at half, linear between', () {
    expect(_full(asleep: 600).duration, 40);
    expect(_full(asleep: 480).duration, 40);
    expect(_full(asleep: 360).duration, 20);
    expect(_full(asleep: 240).duration, 0);
    expect(_full(asleep: 100).duration, 0);
  });

  test('efficiency: full at 90 %, zero at 60 %', () {
    expect(_full(efficiency: 0.9).efficiency, closeTo(20, 1e-9));
    expect(_full(efficiency: 0.75).efficiency, closeTo(10, 1e-9));
    expect(_full(efficiency: 0.6).efficiency, closeTo(0, 1e-9));
    expect(_full(efficiency: 0.3).efficiency, 0);
  });

  test('continuity: full at 10 minutes awake, zero at 90', () {
    expect(_full(awakeAfterOnset: 10).continuity, 15);
    expect(_full(awakeAfterOnset: 50).continuity, 7.5);
    expect(_full(awakeAfterOnset: 90).continuity, 0);
    expect(_full(awakeAfterOnset: 200).continuity, 0);
  });

  test('latency: full at 20 minutes, zero at 60', () {
    expect(_full(latency: 20).latency, 10);
    expect(_full(latency: 40).latency, 5);
    expect(_full(latency: 60).latency, 0);
  });

  test('without onset, continuity and latency score zero', () {
    final score = _full(awakeAfterOnset: null, latency: null);
    expect(score.continuity, 0);
    expect(score.latency, 0);
    expect(score.total, 75);
  });

  test('regularity: the mean distance, full at 15 minutes, zero at 120', () {
    expect(_full(bed: 1380 + 15, wake: 420 - 15).regularity, 15);
    expect(_full(bed: 1380 + 67.5, wake: 420 + 67.5).regularity, 7.5);
    expect(_full(bed: 1380, wake: 420 + 240).regularity, 0);
  });

  test('regularity is measured round the 24-hour clock', () {
    expect(clockDistance(23 * 60 + 50, 10), 20);
    expect(clockDistance(10, 23 * 60 + 50), 20);
    expect(clockDistance(0, 720), 720);
    // Bed 23:50 against 00:10 is 20 minutes; wake 08:00 against 07:00 is
    // 60: a mean of 40, 80/105 of the way to full.
    final targets = const SleepTargets(
      goalMinutes: 480,
      bedTime: 10,
      wakeTime: 420,
    );
    expect(
      fullScore(
        minutesAsleep: 480,
        efficiency: 1,
        minutesAwakeAfterOnset: 0,
        latency: 0,
        bedClock: 23 * 60 + 50,
        wakeClock: 480,
        targets: targets,
      ).regularity,
      closeTo(15 * 80 / 105, 1e-9),
    );
  });

  test('the total is the rounded sum of the parts', () {
    // 20 + 20 + 15 + 10 + 15 = 80, and 30 + 20 + 14.4 + 10 + 15 = 89.4.
    expect(_full(asleep: 360).total, 80);
    expect(_full(asleep: 420, awakeAfterOnset: 13.2).total, 89);
  });

  test('a partial night rescales duration and regularity to 100', () {
    final score = partialScore(
      minutes: 360,
      bedClock: 1380 + 67.5,
      wakeClock: 420 + 67.5,
      targets: _targets,
    );
    expect(
      score,
      const SleepScore(
        total: 50,
        partial: true,
        duration: 20,
        efficiency: null,
        continuity: null,
        latency: null,
        regularity: 7.5,
      ),
    );
  });

  group('scoreManualNight', () {
    test('scores the time between bed and wake', () {
      final score = scoreManualNight(
        DateTime(2026, 12, 5, 23),
        DateTime(2026, 12, 6, 7),
        _targets,
      );
      expect(score.partial, isTrue);
      expect(score.duration, 40);
      expect(score.regularity, 15);
      expect(score.total, 100);
    });

    test('reads bed and wake as clock times', () {
      // 6 hours: 20 points; bed 00:00 and wake 06:00 are 60 minutes off
      // each: 15 · 60/105 points. (20 + 8.571) / 55 · 100 = 51.9.
      final score = scoreManualNight(
        DateTime.utc(2026, 12, 6),
        DateTime.utc(2026, 12, 6, 6),
        _targets,
      );
      expect(score.duration, 20);
      expect(score.regularity, closeTo(15 * 60 / 105, 1e-9));
      expect(score.total, 52);
    });
  });
}
