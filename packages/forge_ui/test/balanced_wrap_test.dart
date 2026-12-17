import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/balanced_wrap.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const width = 360.0;
  const spacing = 16.0;
  const runSpacing = 8.0;

  List<Widget> boxes(List<double> widths) => [
    for (final (i, w) in widths.indexed)
      SizedBox(key: ValueKey(i), width: w, height: 10.0 + i % 3 * 4),
  ];

  /// The children's rects with [wrap] [width] wide (or at most that wide
  /// when [loose]) in a page of [direction].
  Future<List<Rect>> rects(
    WidgetTester tester,
    Widget wrap,
    int count, {
    TextDirection direction = TextDirection.ltr,
    bool loose = false,
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: direction,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: loose
                ? Align(alignment: Alignment.topLeft, child: wrap)
                : wrap,
          ),
        ),
      ),
    );
    return [
      for (var i = 0; i < count; i++) tester.getRect(find.byKey(ValueKey(i))),
    ];
  }

  Widget wrap(List<double> widths) =>
      Wrap(spacing: spacing, runSpacing: runSpacing, children: boxes(widths));
  Widget balanced(List<double> widths) => BalancedWrap(
    spacing: spacing,
    runSpacing: runSpacing,
    children: boxes(widths),
  );

  /// How many children sit on each row, top to bottom.
  List<int> rowCounts(List<Rect> rects) {
    final counts = <double, int>{};
    for (final rect in rects) {
      counts[rect.top] = (counts[rect.top] ?? 0) + 1;
    }
    return [for (final top in counts.keys.toList()..sort()) counts[top]!];
  }

  for (final direction in TextDirection.values) {
    for (final loose in [false, true]) {
      testWidgets('${direction.name}${loose ? ', loose' : ''}: on one row it '
          'lays out as a Wrap', (tester) async {
        for (final widths in [
          <double>[60, 80, 40, 70],
          <double>[56, 56, 56, 56, 56],
          [200.0],
        ]) {
          final expected = await rects(
            tester,
            wrap(widths),
            widths.length,
            direction: direction,
            loose: loose,
          );
          final wrapSize = tester.getSize(find.byType(Wrap));
          final actual = await rects(
            tester,
            balanced(widths),
            widths.length,
            direction: direction,
            loose: loose,
          );
          expect(actual, expected);
          expect(tester.getSize(find.byType(BalancedWrap)), wrapSize);
        }
      });
    }

    testWidgets('${direction.name}: five that overflow one row sit 3 + 2, '
        'in order from the start', (tester) async {
      final widths = List.filled(5, 70.0);
      expect(rowCounts(await rects(tester, wrap(widths), 5)), [4, 1]);

      final placed = await rects(
        tester,
        balanced(widths),
        5,
        direction: direction,
      );

      expect(rowCounts(placed), [3, 2]);
      final rtl = direction == TextDirection.rtl;
      for (final row in [placed.sublist(0, 3), placed.sublist(3)]) {
        expect(rtl ? row.first.right : row.first.left, rtl ? width : 0);
        for (var i = 1; i < row.length; i++) {
          final gap = rtl
              ? row[i - 1].left - row[i].right
              : row[i].left - row[i - 1].right;
          expect(gap, spacing);
        }
      }
      // Rows runSpacing apart, below the first row's tallest child.
      expect(
        placed[3].top,
        placed.take(3).map((r) => r.bottom).reduce((a, b) => a > b ? a : b) +
            runSpacing,
      );
      expect(
        tester.getSize(find.byType(BalancedWrap)).height,
        placed.map((r) => r.bottom).reduce((a, b) => a > b ? a : b),
      );
    });
  }

  testWidgets('other counts: the fewest rows, the longer ones first', (
    tester,
  ) async {
    for (final (count, expected) in [
      (2, [1, 1]),
      (6, [3, 3]),
      (7, [4, 3]),
      (9, [3, 3, 3]),
      (10, [4, 3, 3]),
    ]) {
      final widths = List.filled(count, count == 2 ? 200.0 : 70.0);
      expect(
        rowCounts(await rects(tester, balanced(widths), count)),
        expected,
        reason: '$count children',
      );
    }
  });

  testWidgets('when the even split would not fit, rows break as a Wrap', (
    tester,
  ) async {
    final widths = <double>[150, 150, 30, 30, 30];
    final expected = await rects(tester, wrap(widths), 5);
    final actual = await rects(tester, balanced(widths), 5);

    expect(rowCounts(actual), [2, 3]);
    expect(actual, expected);
  });

  testWidgets('in a baseline Row under IntrinsicHeight its dry baseline '
      'is its laid-out one', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 120,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Text('Aa', style: TextStyle(fontSize: 20)),
                  Expanded(
                    child: BalancedWrap(
                      spacing: spacing,
                      runSpacing: runSpacing,
                      children: [
                        for (final word in ['one', 'two', 'three'])
                          Text(word, style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final wrap = tester.renderObject<RenderBox>(find.byType(BalancedWrap));
    final one = tester.renderObject<RenderBox>(find.text('one'));
    expect(
      wrap.getDryBaseline(wrap.constraints, TextBaseline.alphabetic),
      tester.getTopLeft(find.text('one')).dy -
          tester.getTopLeft(find.byType(BalancedWrap)).dy +
          one.getDryBaseline(one.constraints, TextBaseline.alphabetic)!,
    );
    // Its words sit on the leading text's baseline.
    double baselineOf(String text) {
      final paragraph = tester.renderObject<RenderBox>(find.text(text));
      return tester.getTopLeft(find.text(text)).dy +
          paragraph.getDryBaseline(
            paragraph.constraints,
            TextBaseline.alphabetic,
          )!;
    }

    expect(baselineOf('one'), baselineOf('Aa'));
  });

  group('MonthGrid legend', () {
    const labels = ['Done', 'Light', 'Missed', 'Planned', 'Today'];

    Future<List<Offset>> pumpGrid(
      WidgetTester tester,
      double gridWidth, {
      TextDirection direction = TextDirection.ltr,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          home: Directionality(
            textDirection: direction,
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: gridWidth,
                  child: MonthGrid(
                    month: DateTime(2026, 11),
                    firstWeekday: DateTime.monday,
                    weekdays: const ['M', 'T', 'W', 'T', 'F', 'S', 'S'],
                    stateOf: (_) => DayState.none,
                    legend: {
                      for (final (i, label) in labels.indexed)
                        DayState.values[i + 1]: label,
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return [for (final label in labels) tester.getTopLeft(find.text(label))];
    }

    /// The narrowest grid that still fits the legend on one row, plus [by].
    Future<double> oneRowWidth(WidgetTester tester, double by) async {
      const probe = 400.0;
      await pumpGrid(tester, probe);
      final legend = tester.renderObject<RenderBox>(find.byType(BalancedWrap));
      return legend.getMaxIntrinsicWidth(double.infinity) +
          probe -
          legend.constraints.maxWidth +
          by;
    }

    for (final direction in TextDirection.values) {
      testWidgets('${direction.name}: five items that overflow sit 3 + 2', (
        tester,
      ) async {
        final width = await oneRowWidth(tester, -1);
        final tops = [
          for (final at in await pumpGrid(tester, width, direction: direction))
            at.dy,
        ];

        expect(tops.sublist(0, 3).toSet(), hasLength(1));
        expect(tops.sublist(3).toSet(), hasLength(1));
        expect(tops[3], greaterThan(tops[0]));
      });
    }

    testWidgets('five items that just fit stay on one row', (tester) async {
      final width = await oneRowWidth(tester, 0);
      final at = await pumpGrid(tester, width);

      expect(at.map((o) => o.dy).toSet(), hasLength(1));
    });
  });
}
