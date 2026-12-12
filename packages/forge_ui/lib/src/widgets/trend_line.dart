import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';
import 'chart_paint.dart';

/// A small 2px accent line through [values], oldest first, spread evenly
/// across, over a 7% accent area and its last point marked with a ringed
/// dot: the shape of a trend whose numbers show beside it. Decorative, so
/// screen readers skip it.
class TrendLine extends StatelessWidget {
  const TrendLine({super.key, required this.values})
    : startValue = null,
      endValue = null,
      startLabel = null,
      endLabel = null,
      semanticLabel = null;

  /// The line with its numbers: [startValue] above the first point and
  /// [endValue] above the last, one faint baseline, and [startLabel] and
  /// [endLabel] (the first and last point's dates) under its ends. Screen
  /// readers hear [semanticLabel]. A line of one point shows its dot alone.
  const TrendLine.scaled({
    super.key,
    required this.values,
    required String this.startValue,
    required String this.endValue,
    required String this.startLabel,
    required String this.endLabel,
    required String this.semanticLabel,
  });

  final List<double> values;
  final String? startValue;
  final String? endValue;
  final String? startLabel;
  final String? endLabel;
  final String? semanticLabel;

  static const double _height = 48;
  static const double _scaledHeight = 72;

  /// The room above the scaled line for its labels.
  static const double _labelRoom = 18;

  /// Room at the sides and ends for the dot, so it is never cut.
  static const double _inset = 4;

  static List<Offset> _points(List<double> values, Size size) {
    if (values.isEmpty) return const [];
    final min = values.reduce(math.min);
    final max = values.reduce(math.max);
    final xs = spreadX(values.length, _inset, size.width - _inset);
    return [
      for (final (i, value) in values.indexed)
        Offset(xs[i], scaleY(value, min, max, _inset, size.height - _inset)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final colors = style.colors;
    final startValue = this.startValue;
    if (startValue == null) {
      return ExcludeSemantics(
        child: SizedBox(
          height: _height,
          width: double.infinity,
          child: CustomPaint(
            painter: _TrendPainter(
              values: values,
              color: colors.accent,
              surface: colors.surface,
              baseline: null,
              dot: 4,
            ),
          ),
        ),
      );
    }
    final scaler = MediaQuery.textScalerOf(context);
    // Larger text grows the line with its labels.
    final height = _scaledHeight + 2 * (scaler.scale(11) - 11);
    final label = style.data.copyWith(fontSize: 11, color: colors.inkMuted);
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final size = Size(constraints.maxWidth, height);
                final points = _points(values, size);
                final placed = points.length > 1
                    ? PointValueLabel.place(
                        context,
                        points,
                        startValue,
                        endValue!,
                      )
                    : null;
                return Padding(
                  padding: EdgeInsets.only(
                    top: math.max(scaler.scale(_labelRoom), placed?.above ?? 0),
                  ),
                  child: SizedBox(
                    height: height,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _TrendPainter(
                              values: values,
                              color: colors.accent,
                              surface: colors.surface,
                              baseline: colors.surfaceSunken,
                              dot: 4.5,
                            ),
                          ),
                        ),
                        if (placed != null) ...[
                          PointValueLabel.first(
                            at: points.first,
                            text: startValue,
                            lift: placed.first,
                          ),
                          PointValueLabel.last(
                            at: points.last,
                            text: endValue!,
                            lift: placed.last,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            // The end date goes under the start when both do not fit; both
            // stay under their ends of a line that runs left to right in
            // every language.
            Directionality(
              textDirection: TextDirection.ltr,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: Gap.sm,
                children: [
                  Text(startLabel!, style: label),
                  Text(endLabel!, style: label),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter({
    required this.values,
    required this.color,
    required this.surface,
    required this.baseline,
    required this.dot,
  });

  final List<double> values;
  final Color color;
  final Color surface;

  /// The colour of the faint line along the bottom; none when null.
  final Color? baseline;
  final double dot;

  @override
  void paint(Canvas canvas, Size size) {
    final points = TrendLine._points(values, size);
    if (points.isEmpty) return;
    paintLineArea(canvas, points, size.height, color);
    if (baseline case final baseline?) {
      canvas.drawLine(
        Offset(0, size.height),
        Offset(size.width, size.height),
        Paint()
          ..color = baseline
          ..strokeWidth = 1,
      );
    }
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    paintEndDot(canvas, points.last, dot, color, surface);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.color != color ||
      old.surface != surface ||
      old.baseline != baseline ||
      old.dot != dot ||
      !listEquals(old.values, values);
}
