import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme/forge_style.dart';
import 'skeleton.dart';

/// [path] cut into dashes of [dash] with [gap] between them, as SVG's
/// stroke-dasharray draws it.
Path dashed(Path path, double dash, double gap) {
  final out = Path();
  for (final metric in path.computeMetrics()) {
    var at = 0.0;
    while (at < metric.length) {
      out.addPath(
        metric.extractPath(at, math.min(at + dash, metric.length)),
        Offset.zero,
      );
      at += dash + gap;
    }
  }
  return out;
}

/// [count] evenly spaced x positions from [left] to [right]; the middle when
/// there is one.
List<double> spreadX(int count, double left, double right) => [
  for (var i = 0; i < count; i++)
    count == 1 ? (left + right) / 2 : left + (right - left) * i / (count - 1),
];

/// [value] placed between [bottom] (at [min]) and [top] (at [max]); the
/// middle when the range has no height.
double scaleY(double value, double min, double max, double top, double bottom) {
  if (max == min) return (top + bottom) / 2;
  return bottom - (value - min) / (max - min) * (bottom - top);
}

/// Where a bar of [value] starts, measured up from [bottom] (at zero) to
/// [top] (at [max]). Bars stand on zero rather than on their own lowest
/// value, so a [max] of zero leaves nothing to draw: every bar sits on
/// [bottom], where [scaleY] would put a range with no height half way up.
double scaleBarY(double value, double max, double top, double bottom) =>
    max <= 0 ? bottom : scaleY(value, 0, max, top, bottom);

/// The area of a single series' line: [points] down to [bottom], in [color]
/// at 7%.
void paintLineArea(
  Canvas canvas,
  List<Offset> points,
  double bottom,
  Color color,
) {
  if (points.length < 2) return;
  canvas.drawPath(
    Path()..addPolygon([
      ...points,
      Offset(points.last.dx, bottom),
      Offset(points.first.dx, bottom),
    ], true),
    Paint()..color = color.withValues(alpha: 0.07),
  );
}

/// The dot on a line's last point: [color] to [radius], with a 2px ring in
/// the [surface] colour.
void paintEndDot(
  Canvas canvas,
  Offset at,
  double radius,
  Color color,
  Color surface,
) {
  canvas
    ..drawCircle(at, radius, Paint()..color = color)
    ..drawCircle(
      at,
      radius,
      Paint()
        ..color = surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
}

/// The smallest y any of [lines] reaches between x = [left] and [right], or
/// null when none passes through that span. A line is its points joined in
/// order; a line of one point is that point.
double? highestWithin(Iterable<List<Offset>> lines, double left, double right) {
  double? best;
  void take(double y) {
    if (best == null || y < best!) best = y;
  }

  for (final line in lines) {
    if (line.length == 1 && line.single.dx >= left && line.single.dx <= right) {
      take(line.single.dy);
    }
    for (var i = 1; i < line.length; i++) {
      final (a, b) = line[i - 1].dx <= line[i].dx
          ? (line[i - 1], line[i])
          : (line[i], line[i - 1]);
      if (b.dx < left || a.dx > right) continue;
      double yAt(double x) => b.dx == a.dx
          ? math.min(a.dy, b.dy)
          : a.dy + (b.dy - a.dy) * (x - a.dx) / (b.dx - a.dx);
      take(yAt(math.max(a.dx, left)));
      take(yAt(math.min(b.dx, right)));
    }
  }
  return best;
}

/// A value written above a line's point, 11px: the first one medium in
/// ink-muted at the plot's left edge, the last one semibold in ink with its
/// right edge at the point, each lifted by [lift] (see [liftOver]). A [dot]
/// colour puts a small dot before it, for the values of several series.
/// Positioned, so it goes in the plot's Stack.
class PointValueLabel extends StatelessWidget {
  const PointValueLabel.first({
    super.key,
    required this.at,
    required this.text,
    this.lift = 0,
  }) : last = false,
       dot = null;

  const PointValueLabel.last({
    super.key,
    required this.at,
    required this.text,
    this.lift = 0,
    this.dot,
  }) : last = true;

  /// The point the value belongs to, in the Stack's coordinates.
  final Offset at;
  final String text;
  final bool last;
  final double lift;
  final Color? dot;

  /// How far above the point the label's bottom sits.
  static const double firstRise = 5;
  static const double lastRise = 12;

  /// The gap kept between labels that stack.
  static const double gap = 4;

  /// A dot before the text: its size and the space after it.
  static const double _dotSize = 6;

  static TextStyle _style(ForgeStyle style, bool last) => style.data.copyWith(
    fontSize: 11,
    height: 1,
    fontWeight: last ? FontWeight.w600 : FontWeight.w500,
    color: last ? style.colors.ink : style.colors.inkMuted,
  );

  /// The size of a label of [text], with a dot or not, at the current text
  /// size.
  static Size measure(
    BuildContext context,
    String text, {
    bool last = true,
    bool dot = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style(ForgeStyle.of(context), last)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = Size(
      painter.width + (dot ? _dotSize + Gap.xs : 0),
      painter.height,
    );
    painter.dispose();
    return size;
  }

  /// Where a label of [size] sits for a point [at], lifted by [lift], in the
  /// plot's coordinates.
  static Rect bounds(
    Size size,
    Offset at, {
    required bool last,
    double lift = 0,
  }) {
    final bottom = at.dy - (last ? lastRise : firstRise) - lift;
    return Rect.fromLTWH(
      last ? at.dx - size.width : 0,
      bottom - size.height,
      size.width,
      size.height,
    );
  }

  /// How far the label of a point [at] must rise so that it clears, by
  /// [gap], the highest part of every one of [lines] within its width.
  static double liftOver(
    Size size,
    Offset at,
    Iterable<List<Offset>> lines, {
    required bool last,
  }) {
    final rect = bounds(size, at, last: last);
    final top = highestWithin(lines, rect.left, rect.right);
    return top == null ? 0 : math.max(0, rect.bottom - (top - gap));
  }

  /// The lifts of the first and last value of one line through [points],
  /// and how far above the plot's top they then reach, clear of the line
  /// and of any [also] drawn across the plot.
  static ({double first, double last, double above}) place(
    BuildContext context,
    List<Offset> points,
    String first,
    String last, {
    List<List<Offset>> also = const [],
  }) {
    final lines = [points, ...also];
    final firstSize = measure(context, first, last: false);
    final lastSize = measure(context, last);
    final firstLift = liftOver(firstSize, points.first, lines, last: false);
    final lastLift = liftOver(lastSize, points.last, lines, last: true);
    final top = math.min(
      bounds(firstSize, points.first, last: false, lift: firstLift).top,
      bounds(lastSize, points.last, last: true, lift: lastLift).top,
    );
    return (first: firstLift, last: lastLift, above: math.max(0, -top));
  }

  /// The room a plot needs above it for labels [stacked] high, whose
  /// highest point sits [top] below the plot's top, and for labels reaching
  /// [above] its top.
  static double room(
    BuildContext context, {
    int stacked = 1,
    double top = 0,
    double above = 0,
  }) {
    final label = MediaQuery.textScalerOf(context).scale(11);
    return math.max(
      above,
      math.max(0, label + lastRise + (stacked - 1) * (label + gap) - top),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final label = Text(
      text,
      maxLines: 1,
      softWrap: false,
      style: _style(style, last),
    );
    final dot = this.dot;
    return Positioned(
      left: last ? at.dx : 0,
      top: at.dy - (last ? lastRise : firstRise) - lift,
      child: FractionalTranslation(
        translation: Offset(last ? -1 : 0, -1),
        // The chart's own label tells screen readers what it shows.
        child: ExcludeSemantics(
          child: dot == null
              ? label
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: Gap.xs,
                  children: [
                    Container(
                      width: _dotSize,
                      height: _dotSize,
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    label,
                  ],
                ),
        ),
      ),
    );
  }
}

/// The index of the x in [xs] nearest to [x].
int nearest(List<double> xs, double x) {
  var best = 0;
  for (var i = 1; i < xs.length; i++) {
    if ((xs[i] - x).abs() < (xs[best] - x).abs()) best = i;
  }
  return best;
}

/// A dashed rounded outline in [color], [dash] long and [gap] apart, drawn
/// inside the edge as a CSS dashed border is.
class DashedOutlinePainter extends CustomPainter {
  const DashedOutlinePainter({
    required this.color,
    required this.width,
    required this.radius,
    required this.dash,
    required this.gap,
  });

  final Color color;
  final double width;

  /// Corner radius; half the side draws a circle.
  final double radius;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(width / 2),
      );
    canvas.drawPath(
      dashed(path, dash, gap),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );
  }

  @override
  bool shouldRepaint(DashedOutlinePainter old) =>
      old.color != color ||
      old.width != width ||
      old.radius != radius ||
      old.dash != dash ||
      old.gap != gap;
}

/// A dashed rounded outline in [color], 4px dashes 3px apart.
class DashedBorderPainter extends DashedOutlinePainter {
  const DashedBorderPainter({
    required super.color,
    required super.width,
    required super.radius,
  }) : super(dash: 4, gap: 3);
}

/// The title row of a chart card: the [title] and a [detail] in data
/// ink-muted at 11px.
class ChartTitleRow extends StatelessWidget {
  const ChartTitleRow({super.key, required this.title, required this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: Gap.sm,
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (detail != null)
          Text(
            detail!,
            style: style.data.copyWith(
              fontSize: 11,
              color: style.colors.inkMuted,
            ),
          ),
      ],
    );
  }
}

/// Two labels at the ends of a chart, in data ink-muted at [size].
class ChartEndLabels extends StatelessWidget {
  const ChartEndLabels({
    super.key,
    required this.start,
    required this.end,
    required this.size,
  });

  final String start;
  final String end;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final text = style.data.copyWith(
      fontSize: size,
      color: style.colors.inkMuted,
    );
    // Under a plot that runs left to right in every language; each label
    // reads in the language's direction.
    return Row(
      textDirection: TextDirection.ltr,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: Gap.sm,
      children: [
        Text(start, style: text),
        Text(end, style: text),
      ],
    );
  }
}

/// Two short skeleton bars where a chart's end labels will be.
class ChartEndSkeletons extends StatelessWidget {
  const ChartEndSkeletons({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      SkeletonBar(width: width, height: 10),
      SkeletonBar(width: width, height: 10),
    ],
  );
}
