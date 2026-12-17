import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../icons/forge_icon.dart';
import '../icons/forge_icons.dart';
import '../spacing.dart';
import '../theme/forge_style.dart';
import '../theme/forge_theme.dart';

/// One option of a [ForgeSegmentedControl]. A [locked] option shows a small
/// lock before its label in the normal colours.
class ForgeSegment<T> {
  const ForgeSegment({
    required this.value,
    required this.label,
    this.locked = false,
  });

  final T value;
  final String label;
  final bool locked;
}

/// A 36px sunken track of segments; the chosen one is a surface tablet.
/// The segments share the track equally while every label fits its share;
/// otherwise each takes its label's width and they share what is left
/// evenly, and when even that does not fit, the widest give up room first
/// and cut their labels short. In an [IntrinsicWidth] each segment is as
/// wide as the widest label needs. Tapping an option calls [onChanged], or
/// [onLocked] for a locked one (it opens the paywall instead of switching).
/// The track takes taps across a 44px band.
class ForgeSegmentedControl<T> extends StatefulWidget {
  const ForgeSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.onLocked,
  });

  final List<ForgeSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Required when a segment is locked.
  final ValueChanged<T>? onLocked;

  static const double height = 36;
  static const double _inset = 3;
  static const double _gap = 2;
  static const double _lock = 12;

  @override
  State<ForgeSegmentedControl<T>> createState() =>
      _ForgeSegmentedControlState<T>();
}

class _ForgeSegmentedControlState<T> extends State<ForgeSegmentedControl<T>> {
  final _row = GlobalKey();

  void _tap(ForgeSegment<T> segment) => segment.locked
      ? widget.onLocked!(segment.value)
      : widget.onChanged(segment.value);

  /// What [segment] needs to show whole whichever segment is chosen: its
  /// label chosen, or unchosen behind its lock when it is locked. A locked
  /// segment left chosen is not counted: that rare state cuts its label
  /// rather than move the track.
  double _need(BuildContext context, ForgeSegment<T> segment, TextStyle label) {
    final bold = MediaQuery.boldTextOf(context);
    double labelWidth(FontWeight weight) {
      var style = DefaultTextStyle.of(context).style
          .merge(label.copyWith(fontWeight: weight));
      if (bold) {
        style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
      }
      final painter = TextPainter(
        text: TextSpan(text: segment.label, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.maxIntrinsicWidth;
      painter.dispose();
      return width;
    }

    return 2 * Gap.sm +
        math.max(
          labelWidth(_Segment.chosenWeight),
          segment.locked
              ? ForgeSegmentedControl._lock +
                    Gap.xs +
                    labelWidth(_Segment.weight)
              : 0,
        );
  }

  @override
  Widget build(BuildContext context) {
    final style = ForgeStyle.of(context);
    final p = style.colors;
    final label = Theme.of(context).textTheme.bodySmall!;
    final segments = widget.segments;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      // The band above and below the track picks the segment under x.
      onTapUp: (details) {
        final row = _row.currentContext!.findRenderObject()! as _RenderSegments;
        _tap(
          segments[row.indexAt(row.globalToLocal(details.globalPosition).dx)],
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: (ForgeTheme.tapMin - ForgeSegmentedControl.height) / 2,
        ),
        child: Container(
          height: ForgeSegmentedControl.height,
          padding: const EdgeInsets.all(ForgeSegmentedControl._inset),
          decoration: BoxDecoration(
            color: p.surfaceSunken,
            borderRadius: BorderRadius.circular(style.radii.md),
          ),
          child: _Segments(
            key: _row,
            needs: [
              for (final segment in segments) _need(context, segment, label),
            ],
            gap: ForgeSegmentedControl._gap,
            children: [
              for (final segment in segments)
                _Segment(
                  segment: segment,
                  chosen: segment.value == widget.selected,
                  style: label,
                  onTap: () => _tap(segment),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The segments in a row in reading order, [gap] apart, as wide as
/// [ForgeSegmentedControl] says from what each [needs].
class _Segments extends MultiChildRenderObjectWidget {
  const _Segments({
    super.key,
    required this.needs,
    required this.gap,
    required super.children,
  });

  final List<double> needs;
  final double gap;

  @override
  _RenderSegments createRenderObject(BuildContext context) =>
      _RenderSegments(needs, gap, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderSegments renderObject) =>
      renderObject
        ..needs = needs
        ..gap = gap
        ..textDirection = Directionality.of(context);
}

class _SegmentParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderSegments extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _SegmentParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _SegmentParentData> {
  _RenderSegments(this._needs, this._gap, this._textDirection);

  List<double> _needs;
  set needs(List<double> value) {
    if (listEquals(value, _needs)) return;
    _needs = value;
    markNeedsLayout();
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  set textDirection(TextDirection value) {
    if (value == _textDirection) return;
    _textDirection = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SegmentParentData) {
      child.parentData = _SegmentParentData();
    }
  }

  double get _gaps => _gap * math.max(0, _needs.length - 1);

  /// Each segment's width in a row [width] wide.
  List<double> _widths(double width) {
    final count = _needs.length;
    final room = math.max(0.0, width - _gaps);
    final share = room / count;
    if (_needs.every((need) => need <= share)) {
      return List.filled(count, share);
    }
    final total = _needs.fold<double>(0, (sum, need) => sum + need);
    if (total <= room) {
      final extra = (room - total) / count;
      return [for (final need in _needs) need + extra];
    }
    // Cut the widest down to the width at which all add up to the room.
    final ascending = [..._needs]..sort();
    var left = room;
    var cap = 0.0;
    for (final (i, need) in ascending.indexed) {
      if (need * (count - i) >= left) {
        cap = left / (count - i);
        break;
      }
      left -= need;
    }
    return [for (final need in _needs) math.min(need, cap)];
  }

  /// The index of the segment nearest [dx], in reading order.
  int indexAt(double dx) {
    var nearest = 0;
    var distance = double.infinity;
    for (final (i, child) in getChildrenAsList().indexed) {
      final left = (child.parentData! as _SegmentParentData).offset.dx;
      final away = dx < left
          ? left - dx
          : math.max(0.0, dx - (left + child.size.width));
      if (away < distance) {
        nearest = i;
        distance = away;
      }
    }
    return nearest;
  }

  Size _layout(
    BoxConstraints constraints,
    ChildLayouter layoutChild, {
    void Function(RenderBox child, double x)? place,
  }) {
    final width = constraints.hasBoundedWidth
        ? constraints.maxWidth
        : computeMaxIntrinsicWidth(constraints.maxHeight);
    final height = constraints.hasBoundedHeight
        ? constraints.maxHeight
        : computeMaxIntrinsicHeight(width);
    final widths = _widths(width);
    final rtl = _textDirection == TextDirection.rtl;
    var x = 0.0;
    for (final (i, child) in getChildrenAsList().indexed) {
      layoutChild(
        child,
        BoxConstraints.tightFor(width: widths[i], height: height),
      );
      place?.call(child, rtl ? width - x - widths[i] : x);
      x += widths[i] + _gap;
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() {
    size = _layout(
      constraints,
      ChildLayoutHelper.layoutChild,
      place: (child, x) =>
          (child.parentData! as _SegmentParentData).offset = Offset(x, 0),
    );
  }

  /// Equal segments as wide as the widest needs, as a [Row] of [Expanded]
  /// would ask for them.
  @override
  double computeMinIntrinsicWidth(double height) =>
      computeMaxIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _needs.fold<double>(0, math.max) * _needs.length + _gaps;

  @override
  double computeMinIntrinsicHeight(double width) => getChildrenAsList().fold(
    0,
    (tallest, child) => math.max(tallest, child.getMinIntrinsicHeight(width)),
  );

  @override
  double computeMaxIntrinsicHeight(double width) => getChildrenAsList().fold(
    0,
    (tallest, child) => math.max(tallest, child.getMaxIntrinsicHeight(width)),
  );

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  /// The highest of the segments' baselines; they all sit at the top.
  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    var highest = BaselineOffset.noBaseline;
    _layout(constraints, (child, childConstraints) {
      highest = highest.minOf(
        BaselineOffset(child.getDryBaseline(childConstraints, baseline)),
      );
      return ChildLayoutHelper.dryLayoutChild(child, childConstraints);
    });
    return highest.offset;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.chosen,
    required this.style,
    required this.onTap,
  });

  static const FontWeight weight = FontWeight.w500;
  static const FontWeight chosenWeight = FontWeight.w600;

  final ForgeSegment<T> segment;
  final bool chosen;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final forge = ForgeStyle.of(context);
    final p = forge.colors;
    final ink = chosen ? p.ink : p.inkMuted;
    return Semantics(
      container: true,
      button: true,
      selected: chosen,
      inMutuallyExclusiveGroup: true,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: chosen ? p.surface : null,
          borderRadius: BorderRadius.circular(forge.radii.md),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Gap.xs,
          children: [
            if (segment.locked)
              ForgeIcon(
                ForgeIcons.lock,
                size: ForgeSegmentedControl._lock,
                color: ink,
              ),
            Flexible(
              child: Text(
                segment.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(
                  color: ink,
                  fontWeight: chosen ? chosenWeight : weight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
