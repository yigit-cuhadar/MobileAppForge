import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:forge_motion/forge_motion.dart';
import 'package:vector_math/vector_math_64.dart';

Map<String, Object?> _json(String path) =>
    jsonDecode(File('test/fixtures/$path').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> fixture(String path) => _json(path);

final rigJson = _json('rig.json');
final rig = MotionRig.fromJson(rigJson);
final kits = _json('kits.json');

Map<String, Object?> recipe(String name) => _json('recipes/$name.json');

const recipes = [
  'hang_and_pull',
  'lie_and_press',
  'stand_and_sit',
  'swing_a_straight_leg',
  'band_round_thighs',
  'flip_onto_forearm',
  'pinch_plate',
  'turn_round',
  'walk_forward',
  'ring_on_strap',
  'toss_and_catch',
];

Duration seconds(num value) => Duration(microseconds: (value * 1e6).round());

final metres = (rigJson['metres']! as num).toDouble();

/// A rig-space point (z up, facing -y, metres) in file space.
Vector3 inFile(Vector3 p) => Vector3(p.x, p.z, -p.y) / metres;

/// Bone heads in file space: y up, facing +z, the file's unit.
final heads = [
  for (final head in rigJson['bone_heads']! as List<Object?>)
    inFile(
      Vector3.array([
        for (final v in head! as List<Object?>) (v! as num).toDouble(),
      ]),
    ),
];

/// Where joint [joint] of a sample moves the file-space point [p].
Vector3 moved(Float32List out, int joint, Vector3 p) => Vector3(
  out[joint * 12] * p.x +
      out[joint * 12 + 1] * p.y +
      out[joint * 12 + 2] * p.z +
      out[joint * 12 + 3],
  out[joint * 12 + 4] * p.x +
      out[joint * 12 + 5] * p.y +
      out[joint * 12 + 6] * p.z +
      out[joint * 12 + 7],
  out[joint * 12 + 8] * p.x +
      out[joint * 12 + 9] * p.y +
      out[joint * 12 + 10] * p.z +
      out[joint * 12 + 11],
);
