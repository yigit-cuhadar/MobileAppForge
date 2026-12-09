import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_soundscape/src/schedule.dart';

/// Returns the given doubles in turn; nextInt(n) is floor(double * n).
class ScriptedRandom implements Random {
  ScriptedRandom(this._values);

  final List<double> _values;
  var _i = 0;

  @override
  double nextDouble() => _values[_i++];

  @override
  int nextInt(int max) => (nextDouble() * max).floor();

  @override
  bool nextBool() => nextDouble() >= 0.5;
}

const _s = Duration(seconds: 1);

void _expectWithin(Duration d, Duration min, Duration max) =>
    expect(d >= min && d <= max, isTrue, reason: '$d not in $min..$max');

void main() {
  group('LoopPlanner', () {
    test('crossfades over the maximum, or a quarter of the shortest take', () {
      expect(LoopPlanner([_s * 30, _s * 28], Random()).crossfade, _s * 5);
      expect(LoopPlanner([_s * 30, _s * 12], Random()).crossfade, _s * 3);
    });

    test('maps the random draws to take, start and hold', () {
      final planner = LoopPlanner(
        [_s * 30, _s * 30, _s * 30],
        ScriptedRandom([
          0.5, 0.5, 0.0, // take 1, start 15 s, shortest hold
          0.0,
          1.0,
          1.0, // the first other take: 0; start at the end; longest hold
          0.99, 0.0, 0.5, // the last other take: 2
        ]),
      );
      expect(planner.next(), (take: 1, startAt: _s * 15, hold: _s * 7.5));
      expect(planner.next(), (take: 0, startAt: _s * 30, hold: _s * 20));
      expect(planner.next().take, 2);
    });

    test('never repeats a take and never hears a stretch twice', () {
      final lengths = [_s * 30, _s * 24, _s * 33];
      final planner = LoopPlanner(lengths, Random(7));
      int? last;
      for (var i = 0; i < 1000; i++) {
        final turn = planner.next();
        expect(turn.take, isNot(last));
        last = turn.take;
        final length = lengths[turn.take];
        _expectWithin(turn.startAt, Duration.zero, length);
        expect(turn.hold, greaterThanOrEqualTo(length ~/ 4));
        expect(turn.hold + planner.crossfade * 2, lessThanOrEqualTo(length));
      }
    });

    test('with one take, plays it alone', () {
      final planner = LoopPlanner([_s * 30], Random(1));
      expect(
        [for (var i = 0; i < 5; i++) planner.next().take],
        [0, 0, 0, 0, 0],
      );
    });

    test('refuses no takes or an empty one', () {
      expect(() => LoopPlanner([], Random()), throwsArgumentError);
      expect(() => LoopPlanner([Duration.zero], Random()), throwsArgumentError);
    });
  });

  group('ScatterPlanner', () {
    test('maps the random draws to shot, delay, volume and pan', () {
      final planner = ScatterPlanner(
        4,
        _s * 10,
        _s * 30,
        ScriptedRandom([
          0.5, 0.5, 0.0, 1.0, // shot 2, first delay 5 s, quietest, right
          0.0,
          0.5,
          1.0,
          0.0, // the first other shot: 0; delay 20 s; loudest, left
        ]),
      );
      expect(planner.next(), (shot: 2, delay: _s * 5, volume: 0.5, pan: 0.7));
      final second = planner.next();
      expect(second.shot, 0);
      expect(second.delay, _s * 20);
      expect(second.volume, 1.0);
      expect(second.pan, closeTo(-0.7, 1e-9));
    });

    test('keeps within its ranges and never plays a shot twice running', () {
      final planner = ScatterPlanner(12, _s * 20, _s * 90, Random(3));
      final first = planner.next();
      _expectWithin(first.delay, Duration.zero, _s * 20);
      var last = first.shot;
      final seen = {last};
      for (var i = 0; i < 1000; i++) {
        final turn = planner.next();
        expect(turn.shot, isNot(last));
        last = turn.shot;
        seen.add(last);
        _expectWithin(turn.delay, _s * 20, _s * 90);
        expect(turn.volume, inInclusiveRange(0.5, 1.0));
        expect(turn.pan, inInclusiveRange(-0.7, 0.7));
      }
      expect(seen, hasLength(12));
    });

    test('with one shot, repeats it', () {
      final planner = ScatterPlanner(1, _s, _s * 2, Random(2));
      expect(planner.next().shot, 0);
      expect(planner.next().shot, 0);
    });

    test('scales every gap by its scale', () {
      final planner = ScatterPlanner(
        4,
        _s * 10,
        _s * 30,
        ScriptedRandom([0.5, 1.0, 0.5, 0.5, 0.0, 0.5, 0.5, 0.5]),
      )..scale = 3;
      expect(planner.next().delay, _s * 30);
      expect(planner.next().delay, _s * 60);
    });

    test('rescales a waiting shot by the change, kept off the last one', () {
      final planner = ScatterPlanner(4, _s * 10, _s * 30, Random(1));
      expect(planner.rescale(4, _s * 20, _s * 5), _s * 80);
      expect(planner.scale, 4);
      expect(planner.rescale(2, _s * 80, _s * 5), _s * 40);
      // Half of 2 s would come 2 s after the last shot; the gap is 10 s.
      expect(planner.rescale(1, _s * 2, _s), _s * 9);
      expect(planner.rescale(0.1, _s * 6, null), _s * 0.6);
    });

    test('rescaled in steps waits as long as rescaled at once', () {
      final planner = ScatterPlanner(4, _s * 10, _s * 30, Random(1));
      var left = _s * 60;
      for (final to in [1.5, 2.0, 0.5, 3.0]) {
        left = planner.rescale(to, left, _s * 100);
      }
      expect(left, _s * 180);
    });

    test('refuses no shots or a reversed gap', () {
      expect(() => ScatterPlanner(0, _s, _s, Random()), throwsArgumentError);
      expect(
        () => ScatterPlanner(2, _s * 2, _s, Random()),
        throwsArgumentError,
      );
    });
  });

  group('fadeOut', () {
    test('steps down a quadratic curve to silence', () {
      final steps = fadeOut(1, _s * 30);
      expect(steps, hasLength(fadeSteps));
      expect(steps.every((s) => s.length == _s * 5), isTrue);
      expect(steps.first.gain, closeTo(25 / 36, 1e-9));
      expect(steps[2].gain, closeTo(0.25, 1e-9));
      expect(steps.last.gain, 0);
      for (var i = 1; i < steps.length; i++) {
        expect(steps[i].gain, lessThan(steps[i - 1].gain));
      }
    });

    test('scales from the starting gain and shortens with the time left', () {
      final steps = fadeOut(0.5, _s * 12);
      expect(steps.first.length, _s * 2);
      expect(steps.first.gain, closeTo(0.5 * 25 / 36, 1e-9));
    });
  });

  group('crossfade', () {
    test('keeps the power of the two takes constant', () {
      final steps = crossfade(_s * 5);
      expect(steps, hasLength(crossfadeSteps));
      expect(steps.every((s) => s.length == _s * 5 ~/ 4), isTrue);
      for (final step in steps) {
        expect(
          step.fadeIn * step.fadeIn + step.fadeOut * step.fadeOut,
          closeTo(1, 1e-9),
        );
      }
      expect(steps.first.fadeIn, closeTo(sin(pi / 8), 1e-9));
      expect(steps.last, (length: _s * 5 ~/ 4, fadeIn: 1.0, fadeOut: 0.0));
    });
  });
}
