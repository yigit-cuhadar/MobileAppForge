import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';

import 'package:forge_motion/forge_motion.dart';
import 'package:forge_motion/src/floor.dart';
import 'package:test/test.dart';
import 'package:vector_math/vector_math_64.dart';

import 'fixtures.dart';

void main() {
  final golden = jsonDecode(
    File('test/fixtures/golden.json').readAsStringSync(),
  ) as Map<String, Object?>;

  for (final MapEntry(key: name, value: clips) in golden.entries) {
    for (final clip in (clips! as List<Object?>).cast<Map<String, Object?>>()) {
      final mistake = clip['mistake'] as int?;
      test(
        '$name, ${mistake == null ? 'correct form' : 'mistake $mistake'}',
        () {
          final motion = Motion(
            rig: rig,
            kits: kits,
            recipe: recipe(name),
            mistake: mistake,
          );
          expect(motion.duration, seconds(clip['duration']! as num));
          final samples = (clip['samples']! as List<Object?>)
              .cast<Map<String, Object?>>();
          final bones = rig.bones.length;
          final first = samples.first['gear']! as List<Object?>;
          final floor = clip['floor'] as Map<String, Object?>?;
          final marks = floor == null
              ? null
              : FloorMarks(
                  _travel(recipe(name)),
                  (floor['radius']! as num) * metres,
                );
          expect(
            motion.jointCount,
            bones + first.length + 2 + _markCount(motion, marks),
          );

          // The mesh holds each piece where the first key puts it; through the
          // golden placement there, its vertices are the unit shape's.
          final pieces = [
            for (final (k, piece) in first.cast<Map<String, Object?>>().indexed)
              _Piece(motion.gear, bones + k, piece),
          ];
          expect(samples.first['t'], 0);

          final out = Float32List(motion.jointCount * 12);
          for (final sample in samples) {
            motion.sample(seconds(sample['t']! as num), out);
            final joints = (sample['joints']! as List<Object?>);
            for (var b = 0; b < bones; b++) {
              final want = _rows(joints[b]);
              for (var i = 0; i < 12; i++) {
                expect(
                  out[b * 12 + i],
                  closeTo(want[i], tolerance),
                  reason: '${rig.bones[b]} at ${sample['t']}',
                );
              }
            }
            final gear = (sample['gear']! as List<Object?>)
                .cast<Map<String, Object?>>();
            for (final (k, piece) in gear.indexed) {
              pieces[k].check(out, _rows(piece['matrix']), '${sample['t']}');
            }
            if (marks != null) {
              final want = [
                for (final mark in sample['floor_marks']! as List<Object?>)
                  [
                    for (final v in mark! as List<Object?>)
                      (v! as num).toDouble(),
                  ],
              ];
              expect(marks.count, want.length);
              final ahead = Float64List(marks.count);
              final half = Float64List(marks.count);
              final t = (sample['t']! as num) / (clip['duration']! as num);
              marks.place(t, ahead, half);
              for (var i = 0; i < marks.count; i++) {
                expect(ahead[i] / metres, closeTo(want[i][0], tolerance));
                expect(half[i] / metres, closeTo(want[i][1], tolerance));
              }
              _checkMarks(motion, out, floor!, want, '${sample['t']}');
            }
          }
        },
      );
    }
  }
}

const tolerance = 1e-4;

double _travel(Map<String, Object?> recipe) {
  final [x, y] = [
    for (final v in recipe['travel']! as List<Object?>) v! as num,
  ];
  return math.sqrt(x * x + y * y);
}

/// The motion's floor marks: as many as [marks] gives for its own disc,
/// which the golden's fixed disc does not share, so counted from the mesh.
int _markCount(Motion motion, FloorMarks? marks) {
  if (marks == null) return 0;
  final mesh = motion.gear;
  final part = mesh.partNames.indexOf('floor_mark');
  return {
    for (var v = 0; v < mesh.joints.length; v++)
      if (mesh.vertexParts[v] == part) mesh.joints[v],
  }.length;
}

List<double> _rows(Object? matrix) => [
  for (final row in matrix! as List<Object?>)
    for (final v in row! as List<Object?>) (v! as num).toDouble(),
];

/// A 3x4 row-major matrix as a 4x4 one.
Matrix4 _matrix(List<double> rows) => Matrix4(
  rows[0],
  rows[4],
  rows[8],
  0, //
  rows[1],
  rows[5],
  rows[9],
  0,
  rows[2],
  rows[6],
  rows[10],
  0,
  rows[3],
  rows[7],
  rows[11],
  1,
);

class _Piece {
  _Piece(MotionMesh mesh, this.joint, Map<String, Object?> golden) {
    final placement = _matrix(_rows(golden['matrix']));
    final inverse = Matrix4.inverted(placement);
    for (var v = 0; v < mesh.joints.length; v++) {
      if (mesh.joints[v] != joint) continue;
      expect(mesh.partNames[mesh.vertexParts[v]], golden['colour']);
      final stored = Vector3(
        mesh.positions[3 * v],
        mesh.positions[3 * v + 1],
        mesh.positions[3 * v + 2],
      );
      vertices.add(stored);
      unit.add(inverse.transformed3(stored));
    }
    expect(vertices, isNotEmpty);
    final cylinder = golden['shape'] == 'cyl';
    for (final u in unit) {
      final onSurface = golden['shape'] == 'ball'
          ? (u.length - 1).abs() < 1e-3
          : cylinder
          ? (u.x * u.x + u.y * u.y - 1).abs() < 1e-3 &&
                    u.z.abs() <= 0.5 + 1e-3 ||
                (u.z.abs() - 0.5).abs() < 1e-3 &&
                    u.x * u.x + u.y * u.y <= 1 + 1e-3
          : [u.x, u.y, u.z].every((c) => c.abs() <= 0.5 + 1e-3) &&
                [u.x, u.y, u.z].any((c) => (c.abs() - 0.5).abs() < 1e-3);
      expect(
        onSurface,
        isTrue,
        reason: '$u is not on a unit ${golden['shape']}',
      );
    }
  }

  final int joint;
  final vertices = <Vector3>[];
  final unit = <Vector3>[];

  /// Where the joint moves each vertex is where [placement] puts its unit point.
  void check(Float32List out, List<double> placement, String at) {
    final moved = _matrix(out.sublist(joint * 12, joint * 12 + 12));
    final placed = _matrix(placement);
    for (var i = 0; i < vertices.length; i++) {
      final got = moved.transformed3(vertices[i]);
      final want = placed.transformed3(unit[i]);
      expect(
        (got - want).length,
        lessThan(tolerance),
        reason: 'piece joint $joint at $at',
      );
    }
  }
}

/// Each mark joint of [motion] slides its mark along the golden's `ahead`
/// by the golden distance of the same mark, counted from the centre, and
/// cuts it to the chord of the motion's own disc there.
void _checkMarks(
  Motion motion,
  Float32List out,
  Map<String, Object?> floor,
  List<List<double>> want,
  String at,
) {
  final ahead = Vector3.array([
    for (final v in floor['ahead']! as List<Object?>) (v! as num).toDouble(),
  ]);
  final b = motion.bounds;
  final radius = 0.48 * math.max(b[3] - b[0], b[5] - b[2]);
  final centre = Vector3((b[0] + b[3]) / 2, 0, (b[2] + b[5]) / 2);
  // Across the travel, a quarter turn from ahead seen from above.
  final across = Vector3(-ahead.z, 0, ahead.x);
  final count = motion.jointCount - _floorJoint(motion) - 2;
  final half = count ~/ 2, wantHalf = want.length ~/ 2;
  Vector3 at3(Vector3 p, int joint) =>
      _matrix(out.sublist(joint * 12, joint * 12 + 12)).transformed3(p.clone());
  for (var i = 0; i < count; i++) {
    final joint = _floorJoint(motion) + 2 + i;
    final slide = at3(centre, joint)
      ..sub(centre)
      ..y = 0;
    final distance = slide.dot(ahead);
    expect(
      (slide - ahead * distance).length,
      lessThan(tolerance),
      reason: 'mark $i slides off the travel at $at',
    );
    final j = i - half + wantHalf;
    if (j >= 0 && j < want.length) {
      expect(
        distance,
        closeTo(want[j][0], tolerance),
        reason: 'mark $i at $at',
      );
    }
    final end = at3(centre + across * radius, joint)
      ..sub(at3(centre, joint))
      ..y = 0;
    expect(
      end.length,
      closeTo(
        math.sqrt(math.max(radius * radius - distance * distance, 0)),
        tolerance,
      ),
      reason: 'mark $i length at $at',
    );
  }
}

/// The floor's joint: the one its vertices are bound to.
int _floorJoint(Motion motion) {
  final mesh = motion.gear;
  final floor = mesh.partNames.indexOf('floor');
  return mesh.joints[mesh.vertexParts.indexOf(floor)];
}
