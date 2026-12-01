import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge_model_viewer/forge_model_viewer.dart';

import 'glb_builder.dart';

void main() {
  late Model3D skinned;

  setUpAll(() async {
    skinned = await Model3D.fromGlb(
      skinnedQuadsGlb(
        {'left': quad(-1, -0.5, 0, 0.5, 0), 'right': quad(0, -0.5, 1, 0.5, 0)},
        [0, 1],
      ),
    );
  });

  Future<Uint8List> pixels(
    WidgetTester tester, {
    ModelMotion? motion,
    Duration time = Duration.zero,
    Map<String, Color> partColors = const {},
    Set<String> groundParts = const {},
  }) async {
    final bytes = await tester.runAsync(() async {
      final image = await renderModelStill(
        skinned,
        width: 40,
        height: 30,
        baseColor: const Color(0xFF808080),
        partColors: partColors,
        groundParts: groundParts,
        motion: motion,
        time: time,
      );
      expect(image.width, 40);
      expect(image.height, 30);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  int opaque(Uint8List rgba) => [
    for (var i = 3; i < rgba.length; i += 4)
      if (rgba[i] > 0) i,
  ].length;

  testWidgets('renders the size asked, on a transparent background', (
    tester,
  ) async {
    final rgba = await pixels(tester);
    expect(rgba.length, 40 * 30 * 4);
    expect(opaque(rgba), greaterThan(0));
    expect(opaque(rgba), lessThan(40 * 30));
  });

  testWidgets('colours parts by name', (tester) async {
    final grey = await pixels(tester);
    final red = await pixels(
      tester,
      partColors: {
        'left': const Color(0xFFFF0000),
        'right': const Color(0xFFFF0000),
      },
    );
    expect(red, isNot(grey));
  });

  testWidgets('a posed render differs from the rest pose', (tester) async {
    final rest = await pixels(tester);
    final lifted = await pixels(
      tester,
      motion: _Lift(),
      time: const Duration(milliseconds: 500),
    );
    expect(opaque(lifted), greaterThan(0));
    expect(lifted, isNot(rest));
  });

  testWidgets('frames the model without its ground parts', (tester) async {
    final all = await pixels(tester);
    final withoutRight = await pixels(tester, groundParts: {'right'});
    expect(withoutRight, isNot(all));
  });

  testWidgets('the camera frames the posed model', (tester) async {
    // The lifted pose is taller than the rest pose, yet fills the image
    // as far as the rest pose does: the framing follows the pose.
    int rows(Uint8List rgba) {
      final used = {
        for (var i = 3; i < rgba.length; i += 4)
          if (rgba[i] > 0) i ~/ 4 ~/ 40,
      };
      return used.length;
    }

    final rest = await pixels(tester);
    final lifted = await pixels(
      tester,
      motion: _Lift(),
      time: const Duration(milliseconds: 500),
    );
    expect(rows(lifted), greaterThanOrEqualTo(rows(rest)));
  });
}

class _Lift implements ModelMotion {
  @override
  int get jointCount => 2;

  @override
  Duration get duration => const Duration(seconds: 1);

  @override
  final bounds = Float64List.fromList([-1, -0.5, 0, 1, 1.5, 0]);

  @override
  void sample(Duration time, Float32List out) {
    final lift = time.inMilliseconds >= 500 ? 1.0 : 0.0;
    out.setAll(0, [...translation(0, 0, 0), ...translation(0, lift, 0)]);
  }

  @override
  int get markerCount => 0;

  @override
  void sampleMarkers(Duration time, Float32List out) {}
}
