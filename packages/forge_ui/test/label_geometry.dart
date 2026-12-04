import 'dart:ui';

/// Whether the segment [a]-[b] passes through [rect] (Liang-Barsky).
bool segmentCrosses(Offset a, Offset b, Rect rect) {
  var t0 = 0.0;
  var t1 = 1.0;
  final d = b - a;
  bool clip(double p, double q) {
    if (p == 0) return q >= 0;
    final t = q / p;
    if (p < 0) {
      if (t > t1) return false;
      if (t > t0) t0 = t;
    } else {
      if (t < t0) return false;
      if (t < t1) t1 = t;
    }
    return true;
  }

  return clip(-d.dx, a.dx - rect.left) &&
      clip(d.dx, rect.right - a.dx) &&
      clip(-d.dy, a.dy - rect.top) &&
      clip(d.dy, rect.bottom - a.dy);
}

/// Whether any run of [lines] (each a polyline) passes through [rect].
bool linesCross(Iterable<List<Offset>> lines, Rect rect) => lines.any(
  (line) => [
    for (var i = 1; i < line.length; i++)
      segmentCrosses(line[i - 1], line[i], rect),
  ].any((hit) => hit),
);
