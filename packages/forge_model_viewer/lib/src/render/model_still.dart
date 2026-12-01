import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../model.dart';
import '../motion.dart';
import '../widget/model_viewer_controller.dart';
import 'mesh_renderer.dart';
import 'model_painter.dart';

/// Draws [model] once into an image of [width] x [height] pixels, off screen
/// and on a transparent background.
///
/// A skinned model is posed by [motion] at [time] (which loops), and the
/// camera frames that pose without its [groundParts], centred, as large as
/// the shorter side allows, turned by [yaw] and tilted
/// by [pitch] radians as in a `ModelViewerController`. Without a [motion] the
/// model stands in its rest pose. Parts missing from [partColors] take
/// [baseColor]. The caller disposes the image.
Future<Image> renderModelStill(
  Model3D model, {
  required int width,
  required int height,
  required Color baseColor,
  Map<String, Color> partColors = const {},
  Set<String> groundParts = const {},
  ModelMotion? motion,
  Duration time = Duration.zero,
  double yaw = 0,
  double pitch = 0,
}) {
  assert(width > 0 && height > 0);
  assert(
    motion == null || motion.jointCount == model.jointCount,
    'The motion moves ${motion.jointCount} joints, '
    'the model has ${model.jointCount}',
  );
  final mesh = meshOf(model);
  // Posed once to measure the pose, then again under the camera it sets.
  final measure = MeshRenderer(mesh);
  Float32List? pose;
  if (motion != null) {
    pose = Float32List(motion.jointCount * 12);
    motion.sample(time, pose);
    measure.pose(pose);
  }
  final ground = Uint8List.fromList([
    for (final name in mesh.partNames) groundParts.contains(name) ? 1 : 0,
  ]);
  final renderer = MeshRenderer(mesh, bounds: measure.posedBounds(ground));
  if (pose != null) renderer.pose(pose);
  final controller = ModelViewerController(yaw: yaw, pitch: pitch);
  final motionTime = ValueNotifier(time);
  final painter = ModelPainter(
    renderer: renderer,
    controller: controller,
    baseColor: baseColor,
    partColors: partColors,
    highlightedPart: null,
    highlightColor: baseColor,
    outlinedParts: const {},
    groundParts: groundParts,
    outlineColor: baseColor,
    outlineWidth: 0,
    markers: Float32List(0),
    markerPoints: Float32List(0),
    markerColor: baseColor,
    markerRadius: 0,
    motionTime: motionTime,
  );
  final recorder = PictureRecorder();
  painter.paint(Canvas(recorder), Size(width.toDouble(), height.toDouble()));
  final picture = recorder.endRecording();
  controller.dispose();
  motionTime.dispose();
  return picture.toImage(width, height).whenComplete(picture.dispose);
}
