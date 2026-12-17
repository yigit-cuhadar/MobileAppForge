import 'dart:math' as math;

import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A [Wrap] at the start, its children [spacing] apart and its rows
/// [runSpacing] apart, that never leaves one child alone on a last row:
/// children that do not fit one row are spread over the fewest rows as
/// evenly as their count allows, the longer rows first (five as 3 + 2).
/// When that split would not fit, the rows break as a [Wrap]'s do. On one
/// row it lays out exactly as a [Wrap].
class BalancedWrap extends MultiChildRenderObjectWidget {
  const BalancedWrap({
    super.key,
    required this.spacing,
    required this.runSpacing,
    required super.children,
  });

  final double spacing;
  final double runSpacing;

  @override
  RenderBalancedWrap createRenderObject(BuildContext context) =>
      RenderBalancedWrap(spacing, runSpacing, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderBalancedWrap renderObject,
  ) => renderObject
    ..spacing = spacing
    ..runSpacing = runSpacing
    ..textDirection = Directionality.of(context);
}

class _BalancedWrapParentData extends ContainerBoxParentData<RenderBox> {}

class RenderBalancedWrap extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BalancedWrapParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BalancedWrapParentData> {
  RenderBalancedWrap(this._spacing, this._runSpacing, this._textDirection);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  double _runSpacing;
  set runSpacing(double value) {
    if (value == _runSpacing) return;
    _runSpacing = value;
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
    if (child.parentData is! _BalancedWrapParentData) {
      child.parentData = _BalancedWrapParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _layout(constraints, ChildLayoutHelper.dryLayoutChild);

  @override
  void performLayout() {
    size = _layout(
      constraints,
      ChildLayoutHelper.layoutChild,
      place: (child, offset) =>
          (child.parentData! as _BalancedWrapParentData).offset = offset,
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) => getChildrenAsList().fold(
    0,
    (widest, child) => math.max(widest, child.getMinIntrinsicWidth(height)),
  );

  @override
  double computeMaxIntrinsicWidth(double height) {
    final children = getChildrenAsList();
    return children.fold<double>(
          0,
          (sum, child) => sum + child.getMaxIntrinsicWidth(height),
        ) +
        _spacing * math.max(0, children.length - 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToHighestActualBaseline(baseline);

  /// The highest of the children's baselines where they would sit.
  @override
  double? computeDryBaseline(
    covariant BoxConstraints constraints,
    TextBaseline baseline,
  ) {
    final childConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    var highest = BaselineOffset.noBaseline;
    _layout(
      constraints,
      ChildLayoutHelper.dryLayoutChild,
      place: (child, offset) => highest = highest.minOf(
        BaselineOffset(child.getDryBaseline(childConstraints, baseline)) +
            offset.dy,
      ),
    );
    return highest.offset;
  }

  Size _layout(
    BoxConstraints constraints,
    ChildLayouter layoutChild, {
    void Function(RenderBox child, Offset offset)? place,
  }) {
    final children = getChildrenAsList();
    if (children.isEmpty) return constraints.smallest;
    final sizes = [
      for (final child in children)
        layoutChild(child, BoxConstraints(maxWidth: constraints.maxWidth)),
    ];
    final counts = _rowCounts([
      for (final size in sizes) size.width,
    ], constraints.maxWidth);

    final rows = <(int, int, double, double)>[]; // first, count, width, height
    var first = 0;
    for (final count in counts) {
      final row = sizes.sublist(first, first + count);
      rows.add((
        first,
        count,
        row.fold<double>(0, (sum, size) => sum + size.width) +
            _spacing * (count - 1),
        row.fold<double>(0, (tallest, size) => math.max(tallest, size.height)),
      ));
      first += count;
    }
    final size = constraints.constrain(
      Size(
        rows.fold(0, (widest, row) => math.max(widest, row.$3)),
        rows.fold<double>(0, (sum, row) => sum + row.$4) +
            _runSpacing * (rows.length - 1),
      ),
    );
    if (place == null) return size;

    // As a Wrap places them: from the left, the last child first when
    // right to left.
    final rtl = _textDirection == TextDirection.rtl;
    var y = 0.0;
    for (final (first, count, width, height) in rows) {
      var x = rtl ? math.max(0.0, size.width - width) : 0.0;
      for (var i = 0; i < count; i++) {
        final index = rtl ? first + count - 1 - i : first + i;
        place(children[index], Offset(x, y));
        x += sizes[index].width + _spacing;
      }
      y += height + _runSpacing;
    }
    return size;
  }

  /// How many children each row takes: as a Wrap breaks them, unless the
  /// same number of rows, their counts as even as can be, fits too.
  List<int> _rowCounts(List<double> widths, double maxWidth) {
    bool fits(int first, int count) =>
        widths
                .sublist(first, first + count)
                .fold<double>(0, (sum, width) => sum + width) +
            _spacing * (count - 1) -
            maxWidth <=
        precisionErrorTolerance;

    final greedy = <int>[];
    var first = 0;
    while (first < widths.length) {
      var count = 1;
      while (first + count < widths.length && fits(first, count + 1)) {
        count++;
      }
      greedy.add(count);
      first += count;
    }
    final rows = greedy.length;
    if (rows == 1) return greedy;

    final even = [
      for (var row = 0; row < rows; row++)
        widths.length ~/ rows + (row < widths.length % rows ? 1 : 0),
    ];
    first = 0;
    for (final count in even) {
      if (!fits(first, count)) return greedy;
      first += count;
    }
    return even;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
