import 'dart:math' as math;
import 'dart:typed_data';

import 'package:forge_motion/forge_motion.dart';
import 'package:forge_motion/src/floor.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'fixtures.dart';

/// Kits of the newer fields: a ball turned about the vertical through the
/// kit's origin, a ball on a bone, a ball in an aimed frame, a ball between
/// two points by a value the poses key, and a box that rises with the grips.
final _kits = {
  ...kits,
  'probe': {
    'values': {'angle': 0, 'r': 0.05},
    'pieces': [
      {
        'ball': {
          'turn': [0.3, 0, 1],
          'about': [
            [0, 0, 0],
            [0, 0, 1],
          ],
          'by': r'$angle',
        },
        'r': r'$r',
      },
    ],
  },
  'patch': {
    'values': {'bone': 'thigh_L'},
    'pieces': [
      {
        'ball': {
          'bone': r'$bone',
          'at': [0.02, 0, -0.2],
        },
        'r': 0.03,
      },
    ],
  },
  'aimed': {
    'values': {
      'to': [0, 0, 1],
      'up': [1, 0, 0],
    },
    'pieces': [
      {
        'ball': {
          'aim': [
            [0, 0, 0],
            r'$to',
            r'$up',
          ],
          'at': [0.1, 0.2, 0.3],
        },
        'r': 0.05,
      },
    ],
  },
  'toss': {
    'values': {'free': 0, 'up': 1},
    'pieces': [
      {
        'ball': {
          'between': [
            [0, 0, 1],
            [0.4, 0, r'$up'],
          ],
          't': r'$free',
        },
        'r': 0.05,
      },
    ],
  },
  'lift': {
    'movers': {
      'rise': {
        'follows': {
          'grips': [0, 0, 0],
        },
        'axis': [0, 0, 1],
        'along': [0, 0, 1],
        'from': 'bottom',
      },
    },
    'pieces': [
      {
        'box': {
          'at': [0, 1, 0.5],
          'with': 'rise',
        },
        'size': [0.1, 0.1, 0.1],
      },
    ],
  },
};

/// lie_and_press (keys: top 0, bottom 1.5 and 1.7, top 2.6 and 3.1) with
/// [gear] alone and [change] made.
Motion _press(
  List<Object?> gear, [
  void Function(Map<String, Object?> recipe)? change,
  int? mistake,
]) {
  final spec = recipe('lie_and_press')..['gear'] = gear;
  change?.call(spec);
  return Motion(rig: rig, kits: _kits, recipe: spec, mistake: mistake);
}

Map<String, Object?> _pose(Map<String, Object?> recipe, String name) =>
    (recipe['poses']! as Map<String, Object?>)[name]! as Map<String, Object?>;

/// The middle and the half size of the box round what joint [joint] moves,
/// in rig space.
(Vector3, Vector3) _placed(Motion motion, Duration time, int joint) {
  final out = Float32List(motion.jointCount * 12);
  motion.sample(time, out);
  final mesh = motion.gear;
  final low = Vector3.all(double.infinity);
  final high = Vector3.all(double.negativeInfinity);
  for (var v = 0; v < mesh.joints.length; v++) {
    if (mesh.joints[v] != joint) continue;
    final p = moved(out, joint, Vector3.array(mesh.positions, 3 * v));
    Vector3.min(low, p, low);
    Vector3.max(high, p, high);
  }
  Vector3 inRig(Vector3 p) => Vector3(p.x, -p.z, p.y) * metres;
  return (inRig((low + high) / 2), (inRig(high - low)..absolute()) / 2);
}

Matcher _near(Vector3 want, [double within = 1e-5]) => predicate<Vector3>(
  (got) => got.distanceTo(want) < within,
  'within $within of $want',
);

void main() {
  final bones = rig.bones.length;

  group('a turning point', () {
    test('turns its point right-handed about the axis', () {
      final motion = _press([
        {'kit': 'probe', 'angle': 90},
      ]);
      for (final t in [0.0, 0.8, 2]) {
        expect(
          _placed(motion, seconds(t), bones).$1,
          _near(Vector3(0, 0.3, 1)),
        );
      }
    });
  });

  group('kit values set per pose', () {
    test('blend between the keys with the easing', () {
      final motion = _press([
        {'kit': 'probe'},
      ], (r) => _pose(r, 'bottom')['values'] = {'angle': 90, 'r': 0.1});
      final (start, size) = _placed(motion, Duration.zero, bones);
      expect(start, _near(Vector3(0.3, 0, 1)));
      expect(size.x, closeTo(0.05, 1e-3));
      final (bottom, bottomSize) = _placed(motion, seconds(1.6), bones);
      expect(bottom, _near(Vector3(0, 0.3, 1)));
      expect(bottomSize.x, closeTo(0.1, 1e-3));
      // Half way from rest to rest is half way through the ease.
      final half = 0.3 * math.sqrt1_2;
      expect(
        _placed(motion, seconds(0.75), bones).$1,
        _near(Vector3(half, half, 1)),
      );
    });

    test("a key without the value has the use's own", () {
      final motion = _press([
        {'kit': 'probe', 'angle': 90},
      ], (r) => _pose(r, 'bottom')['values'] = {'angle': 180});
      expect(
        _placed(motion, Duration.zero, bones).$1,
        _near(Vector3(0, 0.3, 1)),
      );
      expect(
        _placed(motion, seconds(1.6), bones).$1,
        _near(Vector3(-0.3, 0, 1)),
      );
    });

    test('one the kit does not declare is not its', () {
      Motion probe(Map<String, Object?> values) => _press([
        {'kit': 'probe'},
      ], (r) => _pose(r, 'bottom')['values'] = values);
      final out = Float32List(probe(const {}).jointCount * 12);
      final plain = probe(const {})..sample(seconds(0.8), out);
      final want = Float32List.fromList(out);
      probe(const {'tilt': 10}).sample(seconds(0.8), out);
      expect(out, want);
      expect(plain.jointCount, rig.bones.length + 3);
    });
  });

  group('a between point keyed by the poses', () {
    Motion toss() => _press([
      {'kit': 'toss'},
    ], (r) => _pose(r, 'bottom')['values'] = {'free': 1, 'up': 1.4});

    test('is at its first point at 0 and its second at 1', () {
      final motion = toss();
      expect(_placed(motion, Duration.zero, bones).$1, _near(Vector3(0, 0, 1)));
      expect(
        _placed(motion, seconds(1.6), bones).$1,
        _near(Vector3(0.4, 0, 1.4)),
      );
    });

    test('moves between them as its value blends between the keys', () {
      // Half way through the ease both values are half way: t 0.5 toward
      // (0.4, 0, 1.2).
      expect(
        _placed(toss(), seconds(0.75), bones).$1,
        _near(Vector3(0.2, 0, 1.1)),
      );
    });
  });

  test('a bone point sits in the bone frame, from its head', () {
    final motion = _press([
      {'kit': 'patch'},
    ]);
    final thigh = rig.bones.indexOf('thigh_L');
    final out = Float32List(motion.jointCount * 12);
    for (final t in [0.0, 0.8, 2]) {
      motion.sample(seconds(t), out);
      final want = moved(
        out,
        thigh,
        heads[thigh] + inFile(Vector3(0.02, 0, -0.2)),
      );
      expect(
        inFile(_placed(motion, seconds(t), bones).$1),
        _near(want, 1e-5 / metres),
      );
    }
  });

  group('a mistake with its own gear', () {
    test('uses it in place of the recipe gear', () {
      final motion = _press(
        [
          {'kit': 'bar'},
        ],
        (r) => (r['mistakes']! as List<Object?>)[0] = {
          ...(r['mistakes']! as List<Object?>)[0]! as Map<String, Object?>,
          'gear': [
            {'kit': 'probe'},
          ],
        },
        0,
      );
      expect(motion.jointCount, bones + 1 + 2);
    });

    test('the correct form keeps the recipe gear', () {
      final motion = _press([
        {'kit': 'bar'},
      ]);
      expect(motion.jointCount, bones + 3 + 2);
    });
  });

  group('a mover from a pose', () {
    test('is where the kit puts it at that pose', () {
      final motion = _press([
        {'kit': 'lift'},
      ]);
      expect(
        _placed(motion, seconds(1.6), bones).$1,
        _near(Vector3(0, 1, 0.5)),
      );
      final top = _placed(motion, Duration.zero, bones).$1;
      expect(top.z, greaterThan(0.6));
    });

    for (final (what, from) in [
      ('the recipe does not have', 'side'),
      ('that is no key of the clip', 'aside'),
    ]) {
      test('from a pose $what is refused', () {
        final kitSet = {
          ..._kits,
          'aimed': {
            'values': {
              'to': [0, 0, 1],
              'up': [1, 0, 0],
            },
            'pieces': [
              {
                'ball': {
                  'aim': [
                    [0, 0, 0],
                    r'$to',
                    r'$up',
                  ],
                  'at': [0.1, 0.2, 0.3],
                },
                'r': 0.05,
              },
            ],
          },
          'lift': {
            'movers': {
              'rise': {
                'follows': {
                  'grips': [0, 0, 0],
                },
                'axis': [0, 0, 1],
                'along': [0, 0, 1],
                'from': from,
              },
            },
            'pieces': (_kits['lift']! as Map<String, Object?>)['pieces'],
          },
        };
        final spec = recipe('lie_and_press')
          ..['gear'] = [
            {'kit': 'lift'},
          ];
        (spec['poses']! as Map<String, Object?>)['aside'] = {
          'extends': 'bottom',
        };
        expect(
          () => Motion(rig: rig, kits: kitSet, recipe: spec),
          throwsFormatException,
        );
      });
    }
  });

  group('the thumb', () {
    // The bottom pose takes the top's hand.
    List<double> sampled(void Function(Map<String, Object?> hand) change) {
      final motion = _press(
        [],
        (r) => change(_pose(r, 'top')['hand']! as Map<String, Object?>),
      );
      final out = Float32List(motion.jointCount * 12);
      motion.sample(seconds(0.8), out);
      return out;
    }

    test('defaults to rolling 1.2 times the curl and no swing', () {
      final plain = sampled((_) {});
      final given = sampled(
        (hand) => hand['thumb'] = [1.2 * ((hand['curl'] ?? 0) as num), 0],
      );
      for (var i = 0; i < plain.length; i++) {
        expect(given[i], closeTo(plain[i], 1e-6));
      }
    });

    test('an open of 0 is a thumb without one', () {
      final plain = sampled((hand) => hand['thumb'] = [20, 30]);
      final given = sampled((hand) => hand['thumb'] = [20, 30, 0]);
      for (var i = 0; i < plain.length; i++) {
        expect(given[i], closeTo(plain[i], 1e-9));
      }
    });

    test('a thumb of more than three numbers is refused', () {
      expect(
        () => sampled((hand) => hand['thumb'] = [20, 30, 90, 0]),
        throwsFormatException,
      );
    });

    for (final (what, thumb) in [
      ('a swing', [0, 30]),
      ('an open', [0, 0, 90]),
    ]) {
      test('$what turns the thumbs only', () {
        final plain = sampled((hand) => hand['thumb'] = [0, 0]);
        final turned = sampled((hand) => hand['thumb'] = thumb);
        final thumbs = [
          rig.bones.indexOf('thumb_L'),
          rig.bones.indexOf('thumb_R'),
        ];
        for (var b = 0; b < bones; b++) {
          final row = [for (var i = 0; i < 12; i++) turned[b * 12 + i]];
          final was = [for (var i = 0; i < 12; i++) plain[b * 12 + i]];
          if (thumbs.contains(b)) {
            expect(row, isNot(orderedEquals(was)), reason: rig.bones[b]);
          } else {
            for (var i = 0; i < 12; i++) {
              expect(row[i], closeTo(was[i], 1e-9), reason: rig.bones[b]);
            }
          }
        }
      });
    }
  });

  group('an aimed point', () {
    for (final (to, up, want) in [
      ([0, 0, 1], [1, 0, 1], Vector3(0.1, 0.2, 0.3)),
      ([0, 1, 0], [0, 0, 1], Vector3(0.2, 0.3, 0.1)),
    ]) {
      test('sits in the frame aimed at $to with x toward $up', () {
        final motion = _press([
          {'kit': 'aimed', 'to': to, 'up': up},
        ]);
        expect(_placed(motion, seconds(0.8), bones).$1, _near(want));
      });
    }

    test('needs three points', () {
      expect(
        () => Motion(
          rig: rig,
          kits: {
            'loose': {
              'pieces': [
                {
                  'ball': {
                    'aim': [
                      [0, 0, 0],
                      [0, 0, 1],
                    ],
                    'at': [0, 0, 0],
                  },
                  'r': 0.05,
                },
              ],
            },
          },
          recipe: recipe('lie_and_press')
            ..['gear'] = [
              {'kit': 'loose'},
            ],
        ),
        throwsFormatException,
      );
    });
  });

  group('travel', () {
    // walk_forward: the left foot stands from 0 to 0.7 s of 2.8, the right
    // steps.
    const travel = [0.0, -1.3];
    final walks = Motion(rig: rig, kits: kits, recipe: recipe('walk_forward'));
    final duration = walks.duration.inMicroseconds;
    final times = [
      for (final f in [0.0, 0.2, 0.45, 0.8]) f * duration,
    ];

    test('a standing foot stays put on the floor', () {
      final out = Float32List(walks.jointCount * 12);
      final foot = rig.bones.indexOf('foot_L');
      Vector3? start;
      for (final f in [0.0, 0.05, 0.12, 0.2, 0.24]) {
        walks.sample(Duration(microseconds: (f * duration).round()), out);
        final onFloor =
            moved(out, foot, heads[foot]) +
            inFile(Vector3(travel[0] * f, travel[1] * f, 0));
        start ??= onFloor;
        expect(onFloor, _near(start, 1e-5 / metres));
      }
    });

    test('a foot steps from and to where its keys put it', () {
      // Every key but the last held a moment, so the clip rests on it: a
      // foot that steps arrives at the ankle its key recorded.
      final spec = recipe('walk_forward');
      final keys = _keys(spec);
      final held = [
        for (final (k, (t, name)) in keys.indexed) ...[
          (2 * t, name),
          if (k < keys.length - 1) (2 * t + 0.1, name),
        ],
      ];
      spec['keys'] = [
        for (final (t, name) in held) [t, name],
      ];
      final motion = Motion(rig: rig, kits: kits, recipe: spec);
      // The last key is the end of the loop, which wraps to its start.
      for (final (t, name) in held.take(held.length - 1)) {
        expect(_drift(motion, spec, t), lessThan(0.005), reason: name);
      }
    });

    test('keeps its feet on the floor at the seam: it does not ease there', () {
      // walk_forward rests on no key, so its poses move as evenly as its
      // floor: at every frame each foot is where its two keys put it, the
      // same way through them as the floor is (within the few millimetres a
      // swinging foot keeps off the chord, keeping the leg's stretch).
      final spec = recipe('walk_forward');
      for (var f = 0; f < 2.8 * 60; f++) {
        expect(_drift(walks, spec, f / 60), lessThan(0.005), reason: '$f');
      }
    });

    test('still eases out of a key it holds at the seam', () {
      // The first key held: the clip rests there, so a moment after the
      // hold it has barely left the first pose while the floor moves on.
      final spec = recipe('walk_forward');
      final keys = _keys(spec);
      spec['keys'] = [
        [0, keys.first.$2],
        for (final (t, name) in keys) [t + 0.2, name],
      ];
      final motion = Motion(rig: rig, kits: kits, recipe: spec);
      expect(_drift(motion, spec, 0.4), greaterThan(0.01));
    });

    test('is at least 0.25 m a loop', () {
      expect(
        () => Motion(
          rig: rig,
          kits: kits,
          recipe: recipe('walk_forward')..['travel'] = [0.1, -0.2],
        ),
        throwsA(
          isFormatException.having(
            (e) => e.message,
            'message',
            'travel must be at least 0.25 m a loop',
          ),
        ),
      );
    });

    test('adds floor marks, each on a joint of its own', () {
      final mesh = walks.gear;
      expect(mesh.partNames.sublist(mesh.partNames.length - 3), [
        'floor',
        'floor_mark',
        'shadow',
      ]);
      final mark = mesh.partNames.indexOf('floor_mark');
      // Just after the floor's and the shadow's.
      final first =
          mesh.joints[mesh.vertexParts.indexOf(
            mesh.partNames.indexOf('floor'),
          )] +
          2;
      final marks = <int, List<int>>{};
      for (var v = 0; v < mesh.joints.length; v++) {
        if (mesh.vertexParts[v] == mark) {
          (marks[mesh.joints[v]] ??= []).add(v);
        }
      }
      expect(marks.keys.toList()..sort(), [
        for (var j = first; j < walks.jointCount; j++) j,
      ]);

      final b = walks.bounds;
      // In metres on the floor, from the disc's centre: along the travel and
      // across it.
      final centre = Vector2((b[0] + b[3]) / 2, -(b[2] + b[5]) / 2) * metres;
      final radius = 0.48 * math.max(b[3] - b[0], b[5] - b[2]) * metres;
      final along = Vector2(travel[0], travel[1]).normalized();
      final distance = Vector2(travel[0], travel[1]).length;
      // A whole number of spacings near 0.5 m per loop.
      final spacing = distance / math.max(1, (distance / 0.5).round());

      /// Per mark on the disc: where it is along the travel and how long.
      List<(double, double)> placed(int micros) {
        final out = Float32List(walks.jointCount * 12);
        walks.sample(Duration(microseconds: micros), out);
        return [
          for (final MapEntry(key: joint, value: vertices) in marks.entries)
            () {
              final points = [
                for (final v in vertices)
                  () {
                    final p = moved(
                      out,
                      joint,
                      Vector3.array(mesh.positions, 3 * v),
                    );
                    final floor = Vector2(p.x, -p.z) * metres - centre;
                    return (floor.dot(along), floor.cross(along));
                  }(),
              ];
              final u =
                  points.map((p) => p.$1).reduce((a, b) => a + b) /
                  points.length;
              for (final p in points) {
                expect((p.$1 - u).abs(), lessThan(0.0061));
              }
              final across = points.map((p) => p.$2.abs()).reduce(math.max);
              return (u, 2 * across);
            }(),
        ]..retainWhere((m) => m.$2 > 1e-6);
      }

      for (final micros in times) {
        final loop = micros / duration;
        final shown = placed(micros.round());
        for (final (u, length) in shown) {
          // On the floor's lattice, moved back with it, cut to the disc.
          final step = (u + distance * loop) / spacing;
          expect((step - step.round()).abs() * spacing, lessThan(1e-6));
          expect(length, closeTo(2 * math.sqrt(radius * radius - u * u), 1e-6));
        }
      }

      // The loop ends with the marks where it starts.
      final start = placed(0);
      expect(start, isNotEmpty);
      start.sort((a, b) => a.$1.compareTo(b.$1));
      final end = placed(duration - 1)..sort((a, b) => a.$1.compareTo(b.$1));
      expect(end.length, start.length);
      for (var i = 0; i < start.length; i++) {
        expect(end[i].$1, closeTo(start[i].$1, 1e-5));
        expect(end[i].$2, closeTo(start[i].$2, 1e-4));
      }
    });
  });

  group('floor marks', () {
    (Float64List, Float64List) placed(FloorMarks marks, double loop) {
      final ahead = Float64List(marks.count), half = Float64List(marks.count);
      marks.place(loop, ahead, half);
      return (ahead, half);
    }

    test('are a whole number per loop, moving back n times a loop', () {
      // 1.3 m a loop: 3 marks a loop, 1.3 / 3 apart; 3 + 1 each side of
      // the centre on a disc of 1 m.
      final marks = FloorMarks(1.3, 1);
      const step = 1.3 / 3;
      expect(marks.count, 7);
      for (final (loop, shift) in [
        (0.0, 0.0),
        (0.1, 0.3 * step),
        (0.5, 0.5 * step),
        (1 / 3, 0.0),
        (0.9, 0.7 * step),
      ]) {
        final (ahead, half) = placed(marks, loop);
        for (var i = 0; i < 7; i++) {
          final d = (i - 3) * step - shift;
          expect(ahead[i], closeTo(d, 1e-9), reason: 'mark $i at $loop');
          expect(half[i], closeTo(math.sqrt(math.max(1 - d * d, 0)), 1e-9));
        }
      }
    });

    test('round the marks a loop half up', () {
      double step(double travel) {
        final (ahead, _) = placed(FloorMarks(travel, 1), 0);
        return ahead[1] - ahead[0];
      }

      expect(step(0.74), closeTo(0.74, 1e-9));
      expect(step(0.75), closeTo(0.375, 1e-9));
      expect(step(1.25), closeTo(1.25 / 3, 1e-9));
      expect(step(0.3), closeTo(0.3, 1e-9));
    });
  });
}

/// The keys of [spec] as (seconds, pose name).
List<(double, String)> _keys(Map<String, Object?> spec) => [
  for (final key in (spec['keys']! as List<Object?>).cast<List<Object?>>())
    ((key[0]! as num).toDouble(), key[1]! as String),
];

/// How far, in metres, an ankle of [motion] at [t] seconds is from where the
/// keys either side put it on the floor: the ankle each asks for, blended as
/// far as the floor has moved between them (the recipe's `travel`), and the
/// floor moved back under the body by then.
double _drift(Motion motion, Map<String, Object?> spec, double t) {
  final keys = _keys(spec);
  final poses = spec['poses']! as Map<String, Object?>;
  final travel = Vector2.array([
    for (final v in spec['travel']! as List<Object?>) (v! as num).toDouble(),
  ]);
  final ankleHeight =
      (((rigJson['bone_heads']! as List<Object?>)[rig.bones.indexOf('foot_L')]!
                  as List<Object?>)[2]!
              as num)
          .toDouble();
  Vector3 asked(String name, String side) => switch ((poses[name]!
      as Map<String, Object?>)['foot_$side']) {
    {'at': [num x, num y]} => Vector3(x.toDouble(), y.toDouble(), ankleHeight),
    {'pos': [num x, num y, num z]} => Vector3(
      x.toDouble(),
      y.toDouble(),
      z.toDouble(),
    ),
    _ => throw StateError('foot_$side of $name'),
  };

  var k = 0;
  while (k < keys.length - 2 && t > keys[k + 1].$1) {
    k++;
  }
  final (t0, from) = keys[k];
  final (t1, to) = keys[k + 1];
  final between = (t - t0) / (t1 - t0);
  final floor = travel * (t / keys.last.$1);
  final out = Float32List(motion.jointCount * 12);
  motion.sample(seconds(t), out);
  var drift = 0.0;
  for (final side in ['L', 'R']) {
    final want = Vector3.zero();
    Vector3.mix(asked(from, side), asked(to, side), between, want);
    want.sub(Vector3(floor.x, floor.y, 0));
    final bone = rig.bones.indexOf('foot_$side');
    final at = moved(out, bone, heads[bone]);
    drift = math.max(drift, (at - inFile(want)).length * metres);
  }
  return drift;
}
