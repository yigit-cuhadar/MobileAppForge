import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/src/widgets/chart_paint.dart';

void main() {
  group('scaleBarY', () {
    test('places a bar between the baseline and the top of the band', () {
      expect(scaleBarY(0, 30, 30, 126), 126);
      expect(scaleBarY(30, 30, 30, 126), 30);
      expect(scaleBarY(15, 30, 30, 126), 78);
    });

    test('leaves nothing drawn when every value is zero', () {
      expect(scaleBarY(0, 0, 30, 126), 126);
    });

    test('keeps zero values on the baseline beside taller ones', () {
      expect(scaleBarY(0, 20, 30, 126), 126);
    });
  });
}
