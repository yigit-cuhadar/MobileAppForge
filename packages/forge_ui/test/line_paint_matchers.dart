import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// Colours read back from a Paint are rounded, so compare by channel.
bool _same(Color a, Color b) =>
    (a.a - b.a).abs() < 0.01 &&
    (a.r - b.r).abs() < 0.01 &&
    (a.g - b.g).abs() < 0.01 &&
    (a.b - b.b).abs() < 0.01;

/// What a line chart's painter draws for one series: the 7% area of
/// [color], the 2px round-capped line, and the end dot of [radius] with its
/// 2px ring in [surface], in that order.
PaintPattern paintsLineWithEndDot({
  required Color color,
  required Color surface,
  required double radius,
}) => paints
  ..something(
    (method, args) =>
        method == #drawPath &&
        (args[1] as Paint).style == PaintingStyle.fill &&
        _same((args[1] as Paint).color, color.withValues(alpha: 0.07)),
  )
  ..something((method, args) {
    if (method != #drawPath) return false;
    final paint = args[1] as Paint;
    return paint.style == PaintingStyle.stroke &&
        _same(paint.color, color) &&
        paint.strokeWidth == 2 &&
        paint.strokeCap == StrokeCap.round &&
        paint.strokeJoin == StrokeJoin.round;
  })
  ..something(
    (method, args) =>
        method == #drawCircle &&
        args[1] == radius &&
        (args[2] as Paint).style == PaintingStyle.fill &&
        _same((args[2] as Paint).color, color),
  )
  ..something(
    (method, args) =>
        method == #drawCircle &&
        args[1] == radius &&
        (args[2] as Paint).style == PaintingStyle.stroke &&
        (args[2] as Paint).strokeWidth == 2 &&
        _same((args[2] as Paint).color, surface),
  );
