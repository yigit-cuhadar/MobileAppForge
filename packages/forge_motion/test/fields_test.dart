import 'dart:math' as math;
import 'dart:typed_data';

import 'package:forge_motion/forge_motion.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'fixtures.dart';

/// Kits of the newer fields: a ball turned about the vertical through the
/// kit's origin, a ball on a bone, and a box that rises with the grips.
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

    test('from a pose the recipe does not have is refused', () {
      final kitSet = {
        ..._kits,
        'lift': {
          ...?(_kits['lift'] as Map<String, Object?>?),
          'movers': {
            'rise': {
              'follows': {
                'grips': [0, 0, 0],
              },
              'axis': [0, 0, 1],
              'along': [0, 0, 1],
              'from': 'side',
            },
          },
        },
      };
      final spec = recipe('lie_and_press')
        ..['gear'] = [
          {'kit': 'lift'},
        ];
      expect(
        () => Motion(rig: rig, kits: kitSet, recipe: spec),
        throwsFormatException,
      );
    });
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

    test('a swing turns the thumbs only', () {
      final plain = sampled((_) {});
      final swung = sampled(
        (hand) => hand['thumb'] = [1.2 * ((hand['curl'] ?? 0) as num), 30],
      );
      final thumbs = [
        rig.bones.indexOf('thumb_L'),
        rig.bones.indexOf('thumb_R'),
      ];
      for (var b = 0; b < bones; b++) {
        final row = [for (var i = 0; i < 12; i++) swung[b * 12 + i]];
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
  });

  group('travel', () {
    // Little enough that the standing feet still reach.
    const travel = [0.02, -0.12];
    Motion walking([List<Object?>? travelled = travel]) {
      final spec = recipe('stand_and_sit');
      if (travelled != null) spec['travel'] = travelled;
      return Motion(rig: rig, kits: kits, recipe: spec);
    }

    final still = walking(null), walks = walking();
    final duration = walks.duration.inMicroseconds;
    final times = [
      for (final f in [0.0, 0.2, 0.45, 0.8]) f * duration,
    ];

    test('a standing foot moves back with the floor', () {
      final a = Float32List(still.jointCount * 12);
      final b = Float32List(walks.jointCount * 12);
      for (final micros in times) {
        final time = Duration(microseconds: micros.round());
        still.sample(time, a);
        walks.sample(time, b);
        final loop = micros / duration;
        final back = inFile(Vector3(-travel[0] * loop, -travel[1] * loop, 0));
        for (final name in ['foot_L', 'foot_R']) {
          final foot = rig.bones.indexOf(name);
          expect(
            moved(b, foot, heads[foot]),
            _near(moved(a, foot, heads[foot]) + back, 1e-5 / metres),
          );
        }
        final pelvis = rig.bones.indexOf('pelvis');
        expect(
          moved(b, pelvis, heads[pelvis]),
          _near(moved(a, pelvis, heads[pelvis]), 1e-9),
        );
      }
    });

    test('adds floor marks on a joint of their own', () {
      expect(walks.jointCount, still.jointCount + 1);
      final mesh = walks.gear;
      expect(mesh.partNames.sublist(mesh.partNames.length - 3), [
        'floor',
        'floor_mark',
        'shadow',
      ]);
      final mark = mesh.partNames.indexOf('floor_mark');
      final b = walks.bounds;
      final centre = Vector2((b[0] + b[3]) / 2, (b[2] + b[5]) / 2);
      final radius = 0.48 * math.max(b[3] - b[0], b[5] - b[2]);
      final marks = [
        for (var v = 0; v < mesh.joints.length; v++)
          if (mesh.vertexParts[v] == mark) v,
      ];
      expect(marks, isNotEmpty);
      final along = Vector2(travel[0], travel[1]).normalized();
      for (final v in marks) {
        expect(mesh.joints[v], walks.jointCount - 1);
        final p = Vector2(mesh.positions[3 * v], -mesh.positions[3 * v + 2]);
        final offset = p - Vector2(centre.x, -centre.y);
        expect(offset.length, lessThan(radius + 0.007 / metres));
        // Every 0.5 m from the centre along the travel, 1.2 cm wide.
        final step = offset.dot(along) * metres / 0.5;
        expect((step - step.round()).abs() * 0.5, lessThan(0.0061));
      }

      final out = Float32List(walks.jointCount * 12);
      for (final micros in times) {
        walks.sample(Duration(microseconds: micros.round()), out);
        final back =
            (Vector2(travel[0], travel[1]).length * micros / duration) % 0.5;
        final shift = inFile(Vector3(-along.x * back, -along.y * back, 0));
        final o = (walks.jointCount - 1) * 12;
        expect(out.sublist(o, o + 12), [
          1, 0, 0, closeTo(shift.x, 1e-6), //
          0, 1, 0, 0,
          0, 0, 1, closeTo(shift.z, 1e-6),
        ]);
      }
    });
  });
}
