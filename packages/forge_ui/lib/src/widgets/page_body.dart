import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A page's content across the page's full width: kept out of the
/// horizontal safe area (a side camera, a status bar column, a landscape
/// notch) and, on a wide screen, centred at [maxWidth]. Backgrounds behind
/// it still reach both edges.
///
/// Descendants see no horizontal safe area: it is taken here once.
class PageBody extends StatelessWidget {
  const PageBody({super.key, this.wide = false, required this.child});

  /// The widest a one-column page reads at.
  static const double maxWidth = 600;

  /// The widest a page of [CardColumns] reads at.
  static const double wideMaxWidth = 960;

  /// Whether the page lays its cards in [CardColumns], which take more room.
  final bool wide;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final max = wide ? wideMaxWidth : maxWidth;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Centred on the page, then pushed off whichever edge is unsafe.
        final margin = math.max(0.0, (constraints.maxWidth - max) / 2);
        return Padding(
          padding: EdgeInsets.only(
            left: math.max(margin, safe.left),
            right: math.max(margin, safe.right),
          ),
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            removeRight: true,
            child: child,
          ),
        );
      },
    );
  }
}

/// Cards in one column on a phone and in two on a wide screen, where each
/// card goes under the shorter column so neither runs long. One column
/// keeps [children] in order; two keep it within each column.
class CardColumns extends MultiChildRenderObjectWidget {
  const CardColumns({super.key, this.spacing = 8, required super.children});

  /// The narrowest a column gets before the cards fall back to one column.
  static const double minColumnWidth = 300;

  /// The gap between cards, across and down.
  final double spacing;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCardColumns(spacing);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderCardColumns).spacing = spacing;
}

class _CardColumnsParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderCardColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardColumnsParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardColumnsParentData> {
  _RenderCardColumns(this._spacing);

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardColumnsParentData) {
      child.parentData = _CardColumnsParentData();
    }
  }

  int _columns(double width) =>
      width >= 2 * CardColumns.minColumnWidth + _spacing ? 2 : 1;

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final columns = _columns(width);
    final columnWidth = (width - _spacing * (columns - 1)) / columns;
    final heights = List<double>.filled(columns, 0);
    var child = firstChild;
    while (child != null) {
      child.layout(
        BoxConstraints.tightFor(width: columnWidth),
        parentUsesSize: true,
      );
      var column = 0;
      for (var i = 1; i < columns; i++) {
        if (heights[i] < heights[column]) column = i;
      }
      final top = heights[column] == 0 ? 0.0 : heights[column] + _spacing;
      (child.parentData! as _CardColumnsParentData).offset = Offset(
        column * (columnWidth + _spacing),
        top,
      );
      heights[column] = top + child.size.height;
      child = childAfter(child);
    }
    size = constraints.constrain(Size(width, heights.reduce(math.max)));
  }

  @override
  double computeMinIntrinsicHeight(double width) => _stackedHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _stackedHeight(width);

  /// One column's height, an upper bound for two.
  double _stackedHeight(double width) {
    var height = 0.0;
    var child = firstChild;
    while (child != null) {
      height += child.getMaxIntrinsicHeight(width);
      child = childAfter(child);
      if (child != null) height += _spacing;
    }
    return height;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
