import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:forge_ui/forge_ui.dart';

import 'package:forge_ui/src/widgets/chart_paint.dart';

import 'label_geometry.dart';
import 'line_paint_matchers.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(Gap.md),
          child: Column(children: [child]),
        ),
      ),
    ),
  );

  ForgePalette colors(WidgetTester tester) =>
      ForgeStyle.of(tester.element(find.byType(Scaffold))).colors;

  group('StatTile with a chart', () {
    testWidgets('sets the chart at the figure\'s right and still opens', (
      tester,
    ) async {
      var taps = 0;
      await pump(
        tester,
        StatTile(
          title: 'Metric A',
          onTap: () => taps++,
          figure: '133.5',
          unit: '[UNIT]',
          caption: '[CAPTION]',
          chart: const TrendLine(values: [1, 3, 2, 4]),
        ),
      );

      final chart = tester.getRect(find.byType(TrendLine));
      final figure = tester.getRect(find.text('133.5'));
      expect(chart.width, 140);
      expect(chart.left, greaterThan(figure.right));
      await tester.tap(find.byType(TrendLine));
      expect(taps, 1);
    });
  });

  group('TrendLine', () {
    testWidgets('the plain line is skipped by screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, const TrendLine(values: [1, 2]));

      expect(
        find.descendant(
          of: find.byType(TrendLine),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(TrendLine)).height, 48);
      semantics.dispose();
    });

    testWidgets('the scaled line shows its end values, no axis, and reads '
        'its label', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        const TrendLine.scaled(
          values: [72.5, 71, 70.4],
          startValue: '72.5',
          endValue: '70.4',
          startLabel: 'Aug 26',
          endLabel: 'Nov 18',
          semanticLabel: 'Metric, last 12 weeks',
        ),
      );

      for (final label in ['72.5', '70.4', 'Aug 26', 'Nov 18']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Metric, last 12 weeks'), findsOneWidget);
      // The first value stands at the line's left edge and the last at its
      // right, both above the line; the dates sit under it.
      final line = tester.getRect(find.byType(CustomPaint).last);
      expect(tester.getTopLeft(find.text('72.5')).dx, line.left);
      expect(tester.getTopRight(find.text('70.4')).dx, lessThan(line.right));
      expect(
        tester.getBottomLeft(find.text('72.5')).dy,
        lessThan(tester.getTopLeft(find.text('Aug 26')).dy),
      );
      expect(tester.getTopLeft(find.text('Aug 26')).dx, line.left);
      // No axis column to the left of the line.
      expect(line.left, tester.getTopLeft(find.byType(TrendLine)).dx);
      semantics.dispose();
    });

    Finder trendPaint() => find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_TrendPainter',
    );

    testWidgets('the small form draws the area, the 2px line and a ringed '
        'dot of 4', (tester) async {
      await pump(tester, const TrendLine(values: [1, 3, 2]));

      expect(
        trendPaint(),
        paintsLineWithEndDot(
          color: colors(tester).accent,
          surface: colors(tester).surface,
          radius: 4,
        ),
      );
      expect(trendPaint(), paintsExactlyCountTimes(#drawLine, 0));
    });

    testWidgets('the scaled form draws a ringed dot of 4.5 and one baseline, '
        'not the old high and low lines', (tester) async {
      await pump(
        tester,
        const TrendLine.scaled(
          values: [72.5, 71, 70.4],
          startValue: '72.5',
          endValue: '70.4',
          startLabel: 'Aug 26',
          endLabel: 'Nov 18',
          semanticLabel: 'Metric, last 12 weeks',
        ),
      );

      expect(
        trendPaint(),
        paintsLineWithEndDot(
          color: colors(tester).accent,
          surface: colors(tester).surface,
          radius: 4.5,
        ),
      );
      final height = tester.getSize(trendPaint()).height;
      expect(
        trendPaint(),
        paints..line(
          p1: Offset(0, height),
          p2: Offset(tester.getSize(trendPaint()).width, height),
          color: colors(tester).surfaceSunken,
        ),
      );
      expect(trendPaint(), paintsExactlyCountTimes(#drawLine, 1));
    });

    testWidgets('the scaled form keeps its first date at the left in a '
        'right-to-left language, reading right to left', (tester) async {
      await pump(
        tester,
        const Directionality(
          textDirection: TextDirection.rtl,
          child: TrendLine.scaled(
            values: [72.5, 71, 70.4],
            startValue: '72.5',
            endValue: '70.4',
            startLabel: 'Aug 26',
            endLabel: 'Nov 18',
            semanticLabel: 'Metric, last 12 weeks',
          ),
        ),
      );

      expect(
        tester.getRect(find.text('Aug 26')).left,
        lessThan(tester.getRect(find.text('Nov 18')).left),
      );
      expect(
        tester.renderObject<RenderParagraph>(find.text('Aug 26')).textDirection,
        TextDirection.rtl,
      );
    });

    testWidgets('the scaled form of one point shows its dot alone, no values', (
      tester,
    ) async {
      await pump(
        tester,
        const TrendLine.scaled(
          values: [72.5],
          startValue: 'FIRST',
          endValue: 'LAST',
          startLabel: 'Aug 26',
          endLabel: 'Nov 18',
          semanticLabel: 'Metric',
        ),
      );

      expect(find.text('FIRST'), findsNothing);
      expect(find.text('LAST'), findsNothing);
      expect(find.text('Aug 26'), findsOneWidget);
      expect(trendPaint(), paints..circle(color: colors(tester).accent));
    });

    testWidgets('the small form has no labels', (tester) async {
      await pump(tester, const TrendLine(values: [1, 3, 2]));

      expect(find.byType(Text), findsNothing);
    });
  });

  group('DayBars', () {
    testWidgets('the busiest day takes the full height, an empty day a '
        'short sunken line', (tester) async {
      await pump(
        tester,
        const SizedBox(
          width: 170,
          child: DayBars(
            days: [
              (label: 'M', value: 0),
              (label: 'T', value: 40),
              (label: 'W', value: 20),
            ],
            color: Color(0xFF2F6E73),
            semanticLabel: '[LABEL]',
          ),
        ),
      );

      final bars = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(DayBars),
              matching: find.byType(Container),
            ),
          )
          .toList();
      double height(int i) => tester.getSize(find.byWidget(bars[i])).height;
      Color? fill(int i) => (bars[i].decoration! as BoxDecoration).color;
      expect([height(0), height(1), height(2)], [3, 40, 20]);
      expect(fill(0), colors(tester).surfaceSunken);
      expect(fill(1), const Color(0xFF2F6E73));
    });
  });

  group('Progress.segmented', () {
    testWidgets('fills the segments before the value and part of the one '
        'it ends in', (tester) async {
      await pump(
        tester,
        const SizedBox(
          width: 300,
          child: Progress.segmented(value: 1.5 / 4, segments: 4),
        ),
      );

      final shares = tester
          .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .map((box) => box.widthFactor)
          .toList();
      expect(shares, [1, 0.5, 0, 0]);
    });
  });

  group('ColorKey', () {
    testWidgets('shows a swatch in each colour before its label', (
      tester,
    ) async {
      await pump(
        tester,
        const ColorKey(
          entries: [
            ColorKeyEntry(Color(0xFFB9D3C4), 'Under [VALUE] · 4'),
            ColorKeyEntry(Color(0xFFA6473C), 'Over [VALUE] · 0'),
          ],
        ),
      );

      final swatches = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => (c.decoration! as BoxDecoration).color)
          .toList();
      expect(swatches, const [Color(0xFFB9D3C4), Color(0xFFA6473C)]);
      expect(
        tester.getTopLeft(find.text('Under [VALUE] · 4')).dx,
        greaterThan(tester.getTopLeft(find.byType(Container).first).dx),
      );
    });
  });

  testWidgets('TrendLine.scaled: a flat line dropping to its last point '
      'does not run through the last value', (tester) async {
    final values = [for (var i = 0; i < 30; i++) 83.0]..[29] = 70;
    await pump(
      tester,
      TrendLine.scaled(
        values: values,
        startValue: '83',
        endValue: '70',
        startLabel: 'a',
        endLabel: 'b',
        semanticLabel: 'Trend',
      ),
    );

    final box = tester.getRect(
      find.descendant(
        of: find.byType(TrendLine),
        matching: find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_TrendPainter',
        ),
      ),
    );
    final xs = spreadX(30, 4, box.width - 4);
    final line = [
      for (final (i, v) in values.indexed)
        box.topLeft + Offset(xs[i], scaleY(v, 70, 83, 4, box.height - 4)),
    ];
    expect(linesCross([line], tester.getRect(find.text('70'))), isFalse);
    expect(linesCross([line], tester.getRect(find.text('83'))), isFalse);
    expect(
      tester.getRect(find.text('70')).right,
      moreOrLessEquals(line.last.dx, epsilon: 0.01),
    );
  });
}
