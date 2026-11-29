import 'dart:math' as math;
import 'dart:typed_data';

/// About how far apart the floor marks are, in metres.
const _spacing = 0.5;

/// Where the floor marks of a recipe that travels are (recipe.py's
/// `floor_marks`), in metres: strips across the travel, a whole number of
/// them per loop's travel so they are back where they started after each
/// loop, moving back as the floor does and cut to a disc's chord.
class FloorMarks {
  FloorMarks(double travel, this._radius)
    : _perLoop = math.max(1, (travel / _spacing + 0.5).floor()) {
    _step = travel / _perLoop;
    _half = (_radius / _step).floor() + 1;
  }

  final double _radius;
  final int _perLoop;
  late final double _step;
  late final int _half;

  /// The same marks, in the same order, at every moment.
  int get count => 2 * _half + 1;

  /// Writes per mark, [loop] of the way through the clip, how far ahead of
  /// the disc's centre it is and half its length: nothing off the disc.
  void place(double loop, Float64List ahead, Float64List half) {
    final shift = _step * (_perLoop * loop % 1);
    for (var i = 0; i < count; i++) {
      final d = ahead[i] = (i - _half) * _step - shift;
      half[i] = math.sqrt(math.max(_radius * _radius - d * d, 0));
    }
  }
}
