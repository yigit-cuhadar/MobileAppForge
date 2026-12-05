import 'dart:io';

import 'package:forge_sleep/forge_sleep.dart';
import 'package:forge_sleep/src/night_analysis.dart';
import 'package:test/test.dart';

import 'night_builder.dart';

const _targets = SleepTargets(goalMinutes: 480, bedTime: 1380, wakeTime: 420);

// 2026-12-05T23:00+03:00, the builder's default start.
final _start = DateTime.utc(2026, 12, 5, 20);

NightAnalysis _analyse(
  List<double?> night, {
  Map<int, int> moves = const {},
  int restlessMoves = 2,
  String startedAt = '2026-12-05T23:00:00.000+03:00',
  bool end = true,
  String endOffset = '+03:00',
  int? epochCount,
  SleepTargets targets = _targets,
}) => analyseNight(
  NightLog.parse(
    nightText(
      night,
      moves: moves,
      restlessMoves: restlessMoves,
      startedAt: startedAt,
      end: end,
      endOffset: endOffset,
      epochCount: epochCount,
    ),
  ),
  targets,
);

DateTime _at(num minutes) =>
    _start.add(Duration(seconds: (minutes * 60).round()));

StageSegment _seg(num from, num to, SleepStage stage) =>
    StageSegment(_at(from), _at(to), stage);

const _awake = SleepStage.awake;
const _light = SleepStage.light;
const _deep = SleepStage.deep;
const _unknown = SleepStage.unknown;

void main() {
  test('percentile interpolates between closest ranks', () {
    expect(percentile([1, 2, 3, 4], 0.5), 2.5);
    expect(percentile([0, 10], 0.95), 9.5);
    expect(percentile([5], 0.2), 5);
    expect(percentile([], 0.5), 0);
  });

  group('normalise', () {
    test('maps the median to 0 and the 95th percentile to 1, clamped', () {
      // 100 minutes: 80 at 1, 20 at 11. Median 1, 95th percentile 11.
      final activity = <double?>[
        for (var m = 0; m < 80; m++) 1.0,
        for (var m = 0; m < 20; m++) 11.0,
      ];
      final n = normalise([...activity, 6.0, 0.5, 30.0, null]);
      // The extra minutes move neither percentile: 81 at or below 1 of 104.
      expect(n.sublist(100), [0.5, 0.0, 1.0, null]);
    });

    test('is 0 everywhere when the 95th percentile equals the median', () {
      expect(normalise([2.0, 2.0, 2.0, null]), [0.0, 0.0, 0.0, null]);
    });
  });

  group('Cole-Kripke', () {
    test('weighs minutes -4 to +2 with 106 54 58 76 230 74 67', () {
      final n = <double?>[0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0];
      final d = coleKripke(n);
      const p = 0.004;
      expect(d[3], 0);
      expect(d[4], closeTo(p * 67, 1e-12));
      expect(d[5], closeTo(p * 74, 1e-12));
      expect(d[6], closeTo(p * 230, 1e-12));
      expect(d[7], closeTo(p * 76, 1e-12));
      expect(d[8], closeTo(p * 58, 1e-12));
      expect(d[9], closeTo(p * 54, 1e-12));
      expect(d[10], closeTo(p * 106, 1e-12));
      expect(d[11], 0);
    });

    test('counts unknown and out-of-range neighbours as 0', () {
      final d = coleKripke([1, null, 1]);
      expect(d[0], closeTo(0.004 * (230 + 67), 1e-12));
      expect(d[1], isNull);
      expect(d[2], closeTo(0.004 * (58 + 230), 1e-12));
    });

    test('one minute at the 95th percentile sleeps, two in a row wake', () {
      expect(coleKripke([0, 1, 0])[1]! < 1, isTrue);
      final two = coleKripke([0, 1, 1, 0]);
      expect(two[1]! >= 1 && two[2]! >= 1, isTrue);
    });
  });

  group('onset, latency and final wake', () {
    test('onset follows the restless start', () {
      // Minute 15 still wakes from the four before it (294 · P = 1.18).
      final a = _analyse(base());
      final m = a.metrics!;
      expect(m.onset, _at(16));
      expect(m.latencyMinutes, 16);
      expect(m.finalWake, _at(240));
      expect(m.minutesAsleep, 224);
      expect(m.awakeMinutes, 16);
      expect(m.awakenings, 0);
      expect(m.minutesAwakeAfterOnset, 0);
      expect(m.efficiency, 224 / 240);
      expect(a.timeline, [_seg(0, 16, _awake), _seg(16, 240, _light)]);
      expect(a.interrupted, isFalse);
      expect(a.lowSignal, isFalse);
    });

    test('needs ten unbroken sleep minutes', () {
      // Sleep 16-19, wake 20-21, sleep from 22.
      final m = _analyse(base([(20, 21, 20.0)])).metrics!;
      expect(m.onset, _at(22));
      expect(m.latencyMinutes, 22);
      expect(m.awakeMinutes, 22);
      expect(m.awakenings, 0);
    });

    test('final wake is the end of the last sleep minute', () {
      // Restless 225-239 wakes 225-239; minute 224 sleeps (141 · P).
      final m = _analyse(base([(225, 239, 20.0)])).metrics!;
      expect(m.finalWake, _at(225));
      expect(m.minutesAsleep, 209);
      expect(m.minutesAwakeAfterOnset, 0);
      expect(m.awakeMinutes, 31);
    });

    test('movements do not count toward onset', () {
      // Sleep 16-19, a movement at 20 (19 at n 0.5), sleep 21-25, then
      // restless 26-40 wakes 26-41: onset waits for 42.
      final a = _analyse(
        minutes(240, [
          (0, 14, 20.0),
          (19, 19, 10.5),
          (20, 20, 20.0),
          (26, 40, 20.0),
        ]),
      );
      expect(a.metrics!.onset, _at(42));
      expect(a.metrics!.latencyMinutes, 42);
      expect(a.metrics!.minutesAsleep, 198);
      expect(a.timeline, [_seg(0, 42, _awake), _seg(42, 240, _light)]);
    });

    test('a night without onset has no sleep', () {
      // Two restless minutes in every six: sleep runs of four.
      final night = [for (var m = 0; m < 60; m++) m % 6 < 2 ? 20.0 : 1.0];
      final a = _analyse(night);
      expect(
        a.metrics,
        const SleepMetrics(
          onset: null,
          finalWake: null,
          latencyMinutes: null,
          minutesAwakeAfterOnset: 0,
          awakenings: 0,
          efficiency: 0,
          awakeMinutes: 60,
          lightMinutes: 0,
          deepMinutes: 0,
        ),
      );
      expect(a.timeline, [_seg(0, 60, _awake)]);
      expect(a.day, DateTime.utc(2026, 12, 6));
      // Wake is the session end, 00:00 against 07:00: no regularity either.
      expect(a.score.total, 0);
    });
  });

  group('movements and awakenings', () {
    test('a one-minute wake between sleep is a light movement', () {
      // 99 at n 0.5 and 100 at n 1: D(100) = (38 + 230) · P = 1.07 wakes,
      // D(99) = (115 + 74) · P = 0.76 and D(101) sleep.
      final a = _analyse(base([(99, 99, 10.5), (100, 100, 20.0)]));
      expect(a.metrics!.awakenings, 0);
      expect(a.metrics!.minutesAwakeAfterOnset, 0);
      expect(a.metrics!.minutesAsleep, 224);
      expect(a.timeline, [_seg(0, 16, _awake), _seg(16, 240, _light)]);
    });

    test('two wake minutes are an awakening', () {
      final a = _analyse(base([(100, 101, 20.0)]));
      expect(a.metrics!.awakenings, 1);
      expect(a.metrics!.minutesAwakeAfterOnset, 2);
      expect(a.metrics!.minutesAsleep, 222);
      expect(a.timeline, [
        _seg(0, 16, _awake),
        _seg(16, 100, _light),
        _seg(100, 102, _awake),
        _seg(102, 240, _light),
      ]);
    });
  });

  group('unknown minutes', () {
    test('a gap is neither asleep nor awake', () {
      // 237 known: median 1, 95th percentile 20 as before.
      final a = _analyse(base([(100, 102, null)]));
      expect(a.interrupted, isTrue);
      expect(a.metrics!.minutesAsleep, 221);
      expect(a.metrics!.awakeMinutes, 16);
      expect(a.metrics!.efficiency, 221 / 237);
      expect(a.timeline, [
        _seg(0, 16, _awake),
        _seg(16, 100, _light),
        _seg(100, 103, _unknown),
        _seg(103, 240, _light),
      ]);
    });

    test('a minute missing its second epoch is unknown', () {
      final a = _analyse(base(), epochCount: 479);
      expect(a.end, _at(239.5));
      expect(a.metrics!.minutesAsleep, 223);
      expect(a.metrics!.finalWake, _at(239));
      expect(a.timeline.last, _seg(239, 239.5, _unknown));
    });

    test('without an end line the session ends with its last epoch', () {
      final a = _analyse(base(), end: false);
      expect(a.end, _at(240));
      expect(a.interrupted, isTrue);
    });
  });

  group('deep', () {
    // Lows at 0.4 stay under 48 of 240 minutes, so the 20th percentile is
    // 1.0 and only they are quiet.
    test('ten quiet minutes or more are deep', () {
      final a = _analyse(base([(30, 49, 0.4)]));
      expect(a.metrics!.deepMinutes, 20);
      expect(a.metrics!.lightMinutes, 204);
      expect(a.timeline, [
        _seg(0, 16, _awake),
        _seg(16, 30, _light),
        _seg(30, 50, _deep),
        _seg(50, 240, _light),
      ]);
    });

    test('nine quiet minutes stay light', () {
      expect(_analyse(base([(30, 38, 0.4)])).metrics!.deepMinutes, 0);
    });

    test('activity at the 20th percentile is not quiet', () {
      // Every sleep minute sits at 1.0, the percentile itself.
      expect(_analyse(base()).metrics!.deepMinutes, 0);
    });

    test('deep starts five minutes clear of a move', () {
      final a = _analyse(base([(30, 49, 0.4)]), moves: {27: 1});
      expect(a.metrics!.deepMinutes, 17);
      expect(a.timeline.sublist(1, 3), [
        _seg(16, 33, _light),
        _seg(33, 50, _deep),
      ]);
    });

    test('a move inside a quiet run splits it', () {
      // 30-39 deep; 41-49 would start at 46, four minutes: light.
      final a = _analyse(base([(30, 49, 0.4)]), moves: {40: 1});
      expect(a.metrics!.deepMinutes, 10);
      expect(a.timeline.sublist(1, 4), [
        _seg(16, 30, _light),
        _seg(30, 40, _deep),
        _seg(40, 240, _light),
      ]);
    });

    test('a light run under five minutes between deep runs is deep', () {
      final a = _analyse(base([(30, 49, 0.4), (53, 72, 0.4)]));
      expect(a.metrics!.deepMinutes, 43);
      expect(a.timeline[2], _seg(30, 73, _deep));
    });

    test('a light run of four minutes between deep runs is deep', () {
      final a = _analyse(base([(30, 49, 0.4), (54, 73, 0.4)]));
      expect(a.metrics!.deepMinutes, 44);
      expect(a.timeline[2], _seg(30, 74, _deep));
    });

    test('a light run of five minutes stays', () {
      final a = _analyse(base([(30, 49, 0.4), (55, 74, 0.4)]));
      expect(a.metrics!.deepMinutes, 40);
      expect(a.timeline[3], _seg(50, 55, _light));
    });

    test('an awakening between deep runs is never merged away', () {
      // Wake 50-51 with moves; the second run starts at 57.
      final a = _analyse(base([(30, 49, 0.4), (50, 51, 20.0), (52, 71, 0.4)]));
      expect(a.metrics!.awakenings, 1);
      expect(a.metrics!.deepMinutes, 35);
      expect(a.timeline.sublist(2, 7), [
        _seg(30, 50, _deep),
        _seg(50, 52, _awake),
        _seg(52, 57, _light),
        _seg(57, 72, _deep),
        _seg(72, 240, _light),
      ]);
    });
  });

  group('low signal', () {
    // 120 minutes, 23:00 to 01:00: a goal of 160 minutes gives 20 duration
    // points, a 01:00 wake target full regularity.
    const targets = SleepTargets(goalMinutes: 160, bedTime: 1380, wakeTime: 60);

    test('no moves and no spread: only times and a partial score', () {
      final a = _analyse(minutes(120), targets: targets);
      expect(a.lowSignal, isTrue);
      expect(a.metrics, isNull);
      expect(a.timeline, [_seg(0, 120, _unknown)]);
      expect(a.end, _at(120));
      expect(a.day, DateTime.utc(2026, 12, 6));
      expect(
        a.score,
        const SleepScore(
          total: 64,
          partial: true,
          duration: 20,
          efficiency: null,
          continuity: null,
          latency: null,
          regularity: 15,
        ),
      );
    });

    test('one move-minute an hour is signal', () {
      final a = _analyse(minutes(120), moves: {10: 1, 70: 1}, targets: targets);
      expect(a.lowSignal, isFalse);
      // Every minute normalises to 0: asleep from the start.
      expect(a.metrics!.latencyMinutes, 0);
      expect(a.metrics!.minutesAsleep, 120);
    });

    test('spread without moves is signal', () {
      expect(_analyse(base(), restlessMoves: 0).lowSignal, isFalse);
    });

    test('spread up to 1.5 times the median is not', () {
      // 95th percentile 1.5, median 1.
      final a = _analyse(minutes(120, [(0, 19, 1.5)]), targets: targets);
      expect(a.lowSignal, isTrue);
    });
  });

  test('day is the local date of the final wake', () {
    // 21:00+03:00 for 240 minutes: final wake 01:00 local on the 6th, which
    // is 22:00 UTC on the 5th.
    final a = _analyse(base(), startedAt: '2026-12-05T21:00:00.000+03:00');
    expect(a.metrics!.finalWake, DateTime.utc(2026, 12, 5, 22));
    expect(a.day, DateTime.utc(2026, 12, 6));
  });

  test('the wake side uses the end\'s offset', () {
    // 23:00+02:00 is 21:00 UTC; restless 465-479 puts the final wake at
    // 04:45 UTC, 05:45 at the end's +01:00: 60 minutes from a 06:45
    // target, 0 from the 23:00 bed target, a mean of 30: 90/105 of 15.
    final a = _analyse(
      minutes(480, [(0, 14, 20.0), (465, 479, 20.0)]),
      startedAt: '2026-10-24T23:00:00.000+02:00',
      endOffset: '+01:00',
      targets: const SleepTargets(
        goalMinutes: 480,
        bedTime: 1380,
        wakeTime: 6 * 60 + 45,
      ),
    );
    expect(a.metrics!.finalWake, DateTime.utc(2026, 10, 25, 4, 45));
    expect(a.offset, const Duration(hours: 2));
    expect(a.wakeOffset, const Duration(hours: 1));
    expect(a.day, DateTime.utc(2026, 10, 25));
    expect(a.score.regularity, closeTo(15 * 90 / 105, 1e-9));
  });

  test('the fixture night', () {
    final log = NightLog.parse(
      File('test/fixtures/night_v1.jsonl').readAsStringSync(),
    );
    expect(log.epochs, hasLength(954));
    expect(log.events.map((e) => e.kind), ['snoring', 'cough']);
    final a = analyseNight(log, _targets);
    expect(a.start, _start);
    expect(a.end, _at(480));
    expect(a.offset, const Duration(hours: 3));
    expect(a.wakeOffset, const Duration(hours: 3));
    expect(a.day, DateTime.utc(2026, 12, 6));
    expect(a.lowSignal, isFalse);
    expect(a.interrupted, isTrue);
    // Restless 0-14 wakes 0-15; deep 60-79 and 83-99 bridged; a movement
    // at 150; the gap 200-202; awake 240-250 round 03:00; deep 300-339
    // starts at 303, six minutes after the move at 297; restless 460-479.
    expect(a.timeline, [
      _seg(0, 16, _awake),
      _seg(16, 60, _light),
      _seg(60, 100, _deep),
      _seg(100, 200, _light),
      _seg(200, 203, _unknown),
      _seg(203, 240, _light),
      _seg(240, 251, _awake),
      _seg(251, 303, _light),
      _seg(303, 340, _deep),
      _seg(340, 460, _light),
      _seg(460, 480, _awake),
    ]);
    expect(
      a.metrics,
      SleepMetrics(
        onset: _at(16),
        finalWake: _at(460),
        latencyMinutes: 16,
        minutesAwakeAfterOnset: 11,
        awakenings: 1,
        efficiency: 430 / 477,
        awakeMinutes: 47,
        lightMinutes: 353,
        deepMinutes: 77,
      ),
    );
    // Duration 190/240 · 40, efficiency 20, continuity 79/80 · 15,
    // latency 10, regularity 15 (bed on time, wake 20 minutes early).
    expect(a.score.duration, closeTo(190 / 240 * 40, 1e-9));
    expect(a.score.efficiency, 20);
    expect(a.score.continuity, closeTo(14.8125, 1e-9));
    expect(a.score.latency, 10);
    expect(a.score.regularity, 15);
    expect(a.score.total, 91);
    expect(a.score.partial, isFalse);
  });
}
