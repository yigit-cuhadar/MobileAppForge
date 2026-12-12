import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_ui/src/widgets/card_frame.dart';

import 'package:forge_ui/src/widgets/chart_paint.dart';

import 'label_geometry.dart';
import 'line_paint_matchers.dart';

String _pointLabel(int i) => 'Point $i';

void _noop() {}

void main() {
  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(Gap.md),
          children: [child],
        ),
      ),
    ),
  );

  Future<void> pumpScaled(WidgetTester tester, double scale, Widget child) =>
      tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          builder: (context, page) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: page!,
          ),
          home: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(Gap.md),
              children: [child],
            ),
          ),
        ),
      );

  /// Text of a point's tag, not the value labels above the line's ends.
  Finder tagText(String text) => find.byWidgetPredicate(
    (w) =>
        w is Text && w.data == text && w.style?.fontWeight == FontWeight.w400,
  );

  ForgePalette colors(WidgetTester tester) =>
      ForgeStyle.of(tester.element(find.byType(Scaffold))).colors;

  group('Chart.line', () {
    Widget line() => Chart.line(
      title: 'Value',
      detail: '— target [VALUE]',
      values: const [5, 4, 3, 2],
      pointLabel: (i) => 'Point $i',
      target: 1,
      startValue: '5',
      endValue: '2',
      startLabel: '12 weeks ago',
      endLabel: 'now · [VALUE]',
      semanticLabel: 'Value over 12 weeks',
    );

    testWidgets('writes the first value above the first point and the last '
        'above the last, with an area under the line', (tester) async {
      await pump(tester, line());

      final first = tester.getRect(find.text('5'));
      final last = tester.getRect(find.text('2'));
      final box = tester.getRect(find.bySemanticsLabel('Value over 12 weeks'));
      expect(first.left, box.left);
      expect(last.right, lessThan(box.right));
      expect(
        tester.widget<Text>(find.text('5')).style,
        isA<TextStyle>()
            .having((t) => t.fontSize, 'size', 11)
            .having((t) => t.fontWeight, 'weight', FontWeight.w500),
      );
      expect(
        tester.widget<Text>(find.text('2')).style,
        isA<TextStyle>()
            .having((t) => t.fontSize, 'size', 11)
            .having((t) => t.fontWeight, 'weight', FontWeight.w600),
      );
      final plot = find.byWidgetPredicate(
        (w) =>
            w is CustomPaint &&
            w.painter.runtimeType.toString() == '_LinePainter',
      );
      expect(
        plot,
        paints
          ..path(color: colors(tester).success)
          ..path(color: colors(tester).accent.withValues(alpha: 0.07)),
      );
    });

    testWidgets('draws the area, the 2px line and a ringed end dot of 4.5', (
      tester,
    ) async {
      await pump(tester, line());

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_LinePainter',
        ),
        paintsLineWithEndDot(
          color: colors(tester).accent,
          surface: colors(tester).surface,
          radius: 4.5,
        ),
      );
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('leaves room above the plot for the last value, at '
          '${scale}x text', (tester) async {
        await pumpScaled(
          tester,
          scale,
          const Chart.line(
            title: 'Value',
            values: [2, 3, 4, 5],
            pointLabel: _pointLabel,
            startValue: 'START',
            endValue: 'END',
            startLabel: 'a',
            endLabel: 'b',
            semanticLabel: 'Value',
          ),
        );

        // The last point is the highest: its label stays under the title.
        expect(
          tester.getRect(find.text('END')).top,
          greaterThanOrEqualTo(tester.getRect(find.text('Value')).bottom),
        );
      });
    }

    testWidgets('a line of one point shows its dot alone, no values', (
      tester,
    ) async {
      await pump(
        tester,
        const Chart.line(
          title: 'Value',
          values: [5],
          pointLabel: _pointLabel,
          startValue: 'START',
          endValue: 'END',
          startLabel: 'a',
          endLabel: 'b',
          semanticLabel: 'Value',
        ),
      );

      expect(find.text('START'), findsNothing);
      expect(find.text('END'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_LinePainter',
        ),
        paints..circle(color: colors(tester).accent),
      );
    });

    testWidgets('a tap shows the nearest point in a tag', (tester) async {
      await pump(tester, line());
      expect(find.textContaining('Point'), findsNothing);

      final chart = find.bySemanticsLabel('Value over 12 weeks');
      final box = tester.getRect(chart);
      await tester.tapAt(Offset(box.left + 2, box.center.dy));
      await tester.pump();
      expect(find.text('Point 0'), findsOneWidget);

      await tester.tapAt(Offset(box.right - 2, box.center.dy));
      await tester.pump();
      expect(find.text('Point 0'), findsNothing);
      expect(find.text('Point 3'), findsOneWidget);

      final tag = tester.widget<Container>(
        find.ancestor(
          of: find.text('Point 3'),
          matching: find.byType(Container),
        ),
      );
      expect((tag.decoration! as BoxDecoration).color, colors(tester).ink);
      expect(
        tester.widget<Text>(find.text('Point 3')).style!.color,
        colors(tester).surface,
      );
    });

    testWidgets('the end labels sit under the line', (tester) async {
      await pump(tester, line());
      expect(find.text('12 weeks ago'), findsOneWidget);
      expect(find.text('now · [VALUE]'), findsOneWidget);
    });
  });

  testWidgets('a bar with a value and no label shows no figure above it', (
    tester,
  ) async {
    await pump(
      tester,
      const Chart.bar(
        title: 'Count · 12 weeks',
        detail: '[UNIT]',
        bars: [
          ChartBar(label: 'A', value: 0),
          ChartBar(label: 'B', value: 30, valueLabel: '30'),
        ],
        current: 1,
        semanticLabel: 'Count over 12 weeks',
      ),
    );

    expect(find.text('30'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('Chart.bar writes values and marks the current bar', (
    tester,
  ) async {
    await pump(
      tester,
      const Chart.bar(
        title: 'Count · this week',
        detail: 'goal [VALUE]',
        bars: [
          ChartBar(label: 'M', value: 8.2, valueLabel: '8.2k'),
          ChartBar(label: 'T', value: 6.2, valueLabel: '6.2k'),
          ChartBar(label: 'W'),
        ],
        current: 1,
        target: 10,
        semanticLabel: 'Count this week',
      ),
    );

    final c = colors(tester);
    expect(tester.widget<Text>(find.text('8.2k')).style?.color, c.inkMuted);
    expect(tester.widget<Text>(find.text('6.2k')).style?.color, c.ink);
    expect(
      tester.widget<Text>(find.text('T')).style?.fontWeight,
      FontWeight.w700,
    );
    expect(find.text('W'), findsOneWidget);
  });

  testWidgets('Chart.bar draws no bar for a negative value', (tester) async {
    await pump(
      tester,
      const Chart.bar(
        title: 'Count · this week',
        bars: [
          ChartBar(label: 'M', value: -2, valueLabel: '-2'),
          ChartBar(label: 'T', value: 4, valueLabel: '4'),
        ],
        semanticLabel: 'Count this week',
      ),
    );

    expect(tester.takeException(), isNull);
    final bar = find.descendant(
      of: find.ancestor(of: find.text('-2'), matching: find.byType(Column)),
      matching: find.byType(Container),
    );
    expect(tester.getSize(bar.first).height, 0);
  });

  testWidgets('small labels sit unwrapped under every other bar', (
    tester,
  ) async {
    await pump(
      tester,
      Chart.bar(
        title: '12 weeks',
        bars: [
          for (var i = 0; i < 12; i++)
            ChartBar(
              label: i.isOdd ? '[DATE] $i' : '',
              value: 40.0 + i,
              valueLabel: '${40 + i}',
            ),
        ],
        current: 11,
        smallLabels: true,
        semanticLabel: 'Minutes over 12 weeks',
      ),
    );

    final label = find.text('[DATE] 1');
    final style = tester.widget<Text>(label).style!;
    expect(style.fontSize, 9);
    expect(style.color, colors(tester).inkMuted);
    // One line, wider than its bar, centred on it.
    expect(tester.getSize(label).height, 12);
    final bar = tester.getRect(
      find.ancestor(of: find.text('41'), matching: find.byType(Expanded)).first,
    );
    final rect = tester.getRect(label);
    expect(rect.width, greaterThan(bar.width));
    expect(rect.center.dx, closeTo(bar.center.dx, 0.5));
    expect(tester.takeException(), isNull);
  });

  group('Chart plotWrapper', () {
    Widget wrapped(Widget plot) => LockedContent(
      locked: true,
      title: 'Locked',
      actionLabel: 'Get',
      onAction: () {},
      child: plot,
    );

    testWidgets('the line chart keeps its title row outside the wrapper', (
      tester,
    ) async {
      await pump(
        tester,
        Chart.line(
          title: 'Value',
          values: const [5, 4, 3, 2],
          pointLabel: (i) => 'Point $i',
          startValue: '5',
          endValue: '2',
          startLabel: 'Start',
          endLabel: 'End',
          semanticLabel: 'Value over 12 weeks',
          plotWrapper: wrapped,
        ),
      );
      expect(
        find.descendant(
          of: find.byType(ImageFiltered),
          matching: find.text('End'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(ImageFiltered),
          matching: find.text('Value'),
        ),
        findsNothing,
      );
      expect(find.text('Value'), findsOneWidget);
    });

    testWidgets('the bar chart keeps its title row outside the wrapper', (
      tester,
    ) async {
      await pump(
        tester,
        Chart.bar(
          title: 'Value',
          bars: const [
            ChartBar(label: 'Mon', value: 3),
            ChartBar(label: 'Tue', value: 5),
          ],
          semanticLabel: 'Value by day',
          plotWrapper: wrapped,
        ),
      );
      expect(
        find.descendant(
          of: find.byType(ImageFiltered),
          matching: find.text('Mon'),
        ),
        findsOneWidget,
      );
      expect(find.text('Value'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ImageFiltered),
          matching: find.text('Value'),
        ),
        findsNothing,
      );
    });
  });

  group('Chart.barDense', () {
    Widget dense() => Chart.barDense(
      title: 'Last 30 days',
      detail: 'goal [VALUE]',
      bars: [
        for (var i = 0; i < 30; i++)
          ChartBar(
            label: 'Day $i',
            value: 4.0 + i % 7,
            valueLabel: '[VALUE] · Day $i',
          ),
      ],
      current: 29,
      target: 10,
      semanticLabel: 'Count over 30 days',
    );

    testWidgets('shows no values and labels only the ends', (tester) async {
      await pump(tester, dense());
      expect(find.textContaining('[VALUE] ·'), findsNothing);
      expect(find.text('Day 0'), findsOneWidget);
      expect(find.text('Day 29'), findsOneWidget);
      expect(find.text('Day 15'), findsNothing);
    });

    Finder denseBars() => find.descendant(
      of: find.byType(Chart),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).borderRadius ==
                const BorderRadius.all(Radius.circular(2)),
      ),
    );

    Color fill(WidgetTester tester, int i) =>
        (tester.widget<Container>(denseBars().at(i)).decoration!
                as BoxDecoration)
            .color!;

    Offset barAt(WidgetTester tester, double i) {
      final box = tester.getRect(find.bySemanticsLabel('Count over 30 days'));
      return Offset(box.left + box.width * (i + 0.5) / 30, box.bottom - 2);
    }

    testWidgets('today in accent, the rest at 55%; a tap shows a bar\'s '
        'tag until the next tap', (tester) async {
      await pump(tester, dense());
      await tester.tapAt(barAt(tester, 10));
      await tester.pump();
      expect(find.text('[VALUE] · Day 10'), findsOneWidget);
      await tester.tapAt(barAt(tester, 10));
      await tester.pump();
      expect(find.textContaining('[VALUE] ·'), findsNothing);

      final c = colors(tester);
      expect(fill(tester, 29), c.accent);
      expect(fill(tester, 9), c.accent.withValues(alpha: 0.55));
      // 2px apart.
      expect(
        tester.getRect(denseBars().at(11)).left -
            tester.getRect(denseBars().at(10)).right,
        closeTo(2, 0.01),
      );
    });

    testWidgets('holding a bar darkens it, fades the rest and shows its tag; '
        'dragging moves it and letting go hides it', (tester) async {
      await pump(tester, dense());
      final gesture = await tester.startGesture(barAt(tester, 10));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(find.text('[VALUE] · Day 10'), findsOneWidget);
      final c = colors(tester);
      expect(fill(tester, 10), c.accent);
      expect(fill(tester, 29), c.accent.withValues(alpha: 0.25));
      expect(fill(tester, 9), c.accent.withValues(alpha: 0.25));

      // The tag sits above the held bar.
      final tag = tester.getRect(find.text('[VALUE] · Day 10'));
      final bar = tester.getRect(denseBars().at(10));
      expect(tag.bottom, lessThan(bar.top));
      expect(tag.center.dx, closeTo(bar.center.dx, 1));
      // The bars stand on the chart's floor.
      final chart = tester.getRect(find.bySemanticsLabel('Count over 30 days'));
      expect(bar.bottom, chart.bottom);

      await gesture.moveTo(barAt(tester, 20));
      await tester.pump();
      expect(find.text('[VALUE] · Day 10'), findsNothing);
      expect(find.text('[VALUE] · Day 20'), findsOneWidget);
      expect(fill(tester, 20), c.accent);

      await gesture.up();
      await tester.pump();
      expect(find.textContaining('[VALUE] ·'), findsNothing);
      expect(fill(tester, 29), c.accent);
      expect(fill(tester, 20), c.accent.withValues(alpha: 0.55));
    });

    testWidgets('screen readers hear each bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, dense());
      expect(find.bySemanticsLabel('Day 10, [VALUE] · Day 10'), findsOneWidget);
      expect(find.bySemanticsLabel('Count over 30 days'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Chart.bar holding', () {
    Widget week() => const Chart.bar(
      title: 'Count · this week',
      bars: [
        ChartBar(
          label: 'M',
          value: 8.2,
          valueLabel: '8.2k',
          tooltip: '8,200 · Mon',
        ),
        ChartBar(
          label: 'T',
          value: 6.2,
          valueLabel: '6.2k',
          tooltip: '6,200 · Tue',
        ),
        ChartBar(label: 'W'),
      ],
      current: 1,
      semanticLabel: 'Count this week',
    );

    testWidgets('shows the tooltip over the held bar, none on an empty one', (
      tester,
    ) async {
      await pump(tester, week());
      final chart = tester.getRect(find.bySemanticsLabel('Count this week'));
      Offset bar(int i) =>
          Offset(chart.left + chart.width * (i + 0.5) / 3, chart.top + 100);

      final gesture = await tester.startGesture(bar(0));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(find.text('8,200 · Mon'), findsOneWidget);

      await gesture.moveTo(bar(2));
      await tester.pump();
      expect(find.text('8,200 · Mon'), findsNothing);
      expect(find.text('6,200 · Tue'), findsNothing);

      await gesture.moveTo(bar(1));
      await tester.pump();
      expect(find.text('6,200 · Tue'), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(find.text('6,200 · Tue'), findsNothing);
    });

    testWidgets('a tap shows the tooltip until a tap on the bar again, '
        'another bar or outside the chart', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            week(),
            const SizedBox(height: 800, child: Text('Below')),
          ],
        ),
      );
      final chart = tester.getRect(find.bySemanticsLabel('Count this week'));
      Offset bar(int i) =>
          Offset(chart.left + chart.width * (i + 0.5) / 3, chart.top + 100);

      await tester.tapAt(bar(0));
      await tester.pump();
      expect(find.text('8,200 · Mon'), findsOneWidget);
      // It stays after the finger is up.
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('8,200 · Mon'), findsOneWidget);

      await tester.tapAt(bar(1));
      await tester.pump();
      expect(find.text('8,200 · Mon'), findsNothing);
      expect(find.text('6,200 · Tue'), findsOneWidget);

      await tester.tapAt(bar(1));
      await tester.pump();
      expect(find.text('6,200 · Tue'), findsNothing);

      await tester.tapAt(bar(0));
      await tester.pump();
      await tester.tapAt(Offset(chart.center.dx, chart.bottom + 40));
      await tester.pump();
      expect(find.text('8,200 · Mon'), findsNothing);

      // An empty bar has nothing to show.
      await tester.tapAt(bar(2));
      await tester.pump();
      expect(find.text('8,200 · Mon'), findsNothing);
      expect(find.text('6,200 · Tue'), findsNothing);

      // The page still scrolls over the chart.
      await tester.tapAt(bar(0));
      await tester.pump();
      await tester.drag(
        find.bySemanticsLabel('Count this week'),
        const Offset(0, -200),
      );
      await tester.pump();
      expect(
        tester.getRect(find.bySemanticsLabel('Count this week')).top,
        lessThan(chart.top),
      );
    });

    testWidgets('screen readers hear each bar\'s tooltip, or its label and '
        'value', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(
        tester,
        const Chart.bar(
          title: 'Count · this week',
          bars: [
            ChartBar(label: 'M', value: 8.2, valueLabel: '8.2k'),
            ChartBar(
              label: 'T',
              value: 6.2,
              valueLabel: '6.2k',
              tooltip: '6,200 · Tue',
            ),
          ],
          semanticLabel: 'Count this week',
        ),
      );
      expect(find.bySemanticsLabel('M, 8.2k'), findsOneWidget);
      expect(find.bySemanticsLabel('6,200 · Tue'), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Chart.bar with a band', () {
    Widget banded({bool card = true}) => Chart.bar(
      title: 'Last 12 weeks',
      bars: const [
        ChartBar(label: '1', value: 8, valueLabel: '8'),
        ChartBar(label: '2', value: 14, valueLabel: '14'),
        ChartBar(label: '3', value: 22, valueLabel: '22'),
      ],
      band: (low: 10, high: 20),
      card: card,
      semanticLabel: 'Count over 12 weeks',
    );

    Color fillOf(WidgetTester tester, String value) {
      final bar = find.descendant(
        of: find.ancestor(of: find.text(value), matching: find.byType(Column)),
        matching: find.byType(Container),
      );
      return (tester.widget<Container>(bar.first).decoration! as BoxDecoration)
          .color!;
    }

    testWidgets('colours each bar by where it lands', (tester) async {
      await pump(tester, banded());
      final c = colors(tester);
      expect(fillOf(tester, '8'), Color.lerp(c.surface, c.accent, 0.4));
      expect(fillOf(tester, '14'), c.accent);
      expect(fillOf(tester, '22'), c.danger);
    });

    testWidgets('the band is a sunken stripe from low to high', (tester) async {
      await pump(tester, banded());
      final stripe = find.byWidgetPredicate(
        (w) => w is ColoredBox && w.color == colors(tester).surfaceSunken,
      );
      final bar14 = find.descendant(
        of: find.ancestor(of: find.text('14'), matching: find.byType(Column)),
        matching: find.byType(Container),
      );
      final band = tester.getRect(stripe);
      final bar = tester.getRect(bar14.first);
      // 14 is 40% of the way from 10 to 20.
      expect(bar.top, closeTo(band.bottom - band.height * 0.4, 0.01));
    });

    testWidgets('without its card it keeps the title only', (tester) async {
      await pump(tester, banded(card: false));
      expect(find.byType(CardFrame), findsNothing);
      expect(find.text('Last 12 weeks'), findsOneWidget);
    });
  });

  testWidgets('loading keeps the title and shimmers the rest', (tester) async {
    await pump(tester, const Chart.loading(title: 'Value', detail: '12 weeks'));
    expect(find.text('Value'), findsOneWidget);
    expect(find.byType(SkeletonBar), findsNWidgets(3));
  });

  testWidgets('empty shows its message and actions', (tester) async {
    var adds = 0;
    await pump(
      tester,
      Chart.empty(
        title: 'Value',
        detail: '12 weeks',
        emptyTitle: 'No entries yet',
        message: 'Add an entry to start the line.',
        actions: [
          ForgeButton(
            label: 'Add entry',
            onPressed: () => adds++,
            variant: ForgeButtonVariant.secondary,
          ),
        ],
      ),
    );
    await tester.tap(find.text('Add entry'));
    expect(adds, 1);
  });

  testWidgets('error retries', (tester) async {
    var retries = 0;
    await pump(
      tester,
      Chart.error(
        title: 'Value',
        detail: '12 weeks',
        errorTitle: "Couldn't load the chart",
        message: 'Check your connection and try again.',
        onRetry: () => retries++,
        retryLabel: 'Retry',
      ),
    );
    await tester.tap(find.text('Retry'));
    expect(retries, 1);
  });

  group('MultiSeriesChart', () {
    String format(double v) => v.toStringAsFixed(1);
    final from = DateTime(2025, 8, 25);
    final to = DateTime(2025, 11, 16);
    ChartPoint at(int day, double value) =>
        (day: DateTime(2025, 8, 25 + day), value: value);

    Widget chart({
      void Function(int)? onSeriesTap,
      VoidCallback? onAdd,
      bool target = false,
      List<ChartSeries>? series,
      String? lockedCaption,
      VoidCallback? onLockedCaptionTap,
      Widget Function(Widget plot)? plotWrapper,
    }) => MultiSeriesChart(
      title: 'Series',
      detail: '12 weeks',
      series:
          series ??
          [
            ChartSeries(
              label: 'Series A',
              points: [at(0, 3), at(40, 2), at(83, 1)],
              format: format,
              look: SeriesLook.accent,
              target: target ? 1.5 : null,
              targetLabel: target ? 'Target' : null,
            ),
            ChartSeries.bars(
              label: 'Series B',
              points: [at(0, 10), at(35, 20), at(77, 30)],
              format: format,
            ),
          ],
      from: from,
      to: to,
      dateLabel: (day) => 'Day ${day.month}/${day.day}',
      startLabel: 'Aug 25',
      endLabel: 'Nov 16',
      onSeriesTap: onSeriesTap ?? (_) {},
      addLabel: 'Add',
      onAdd: onAdd ?? () {},
      lockedCaption: lockedCaption,
      onLockedCaptionTap: onLockedCaptionTap,
      plotWrapper: plotWrapper,
      semanticLabel: 'Series over 12 weeks',
    );

    Rect plot(WidgetTester tester) =>
        tester.getRect(find.bySemanticsLabel('Series over 12 weeks'));

    testWidgets('a plot wrapper blurs the plot and its end labels only', (
      tester,
    ) async {
      var gets = 0;
      await pump(
        tester,
        chart(
          plotWrapper: (plot) => LockedContent(
            locked: true,
            title: 'Locked',
            actionLabel: 'Get',
            onAction: () => gets++,
            child: plot,
          ),
        ),
      );
      final blurred = find.descendant(
        of: find.byType(ImageFiltered),
        matching: find.text('Aug 25'),
      );
      expect(blurred, findsOneWidget);
      for (final text in ['Series', '12 weeks', 'Series A', 'Add']) {
        expect(
          find.descendant(
            of: find.byType(ImageFiltered),
            matching: find.text(text),
          ),
          findsNothing,
          reason: text,
        );
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await tester.tap(find.text('Get'));
      expect(gets, 1);
    });

    Finder plotPainter() => find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_PlotPainter',
    );

    testWidgets('one series has an area under it and both of its end values; '
        'several have no area', (tester) async {
      final one = [
        ChartSeries(
          label: 'Series A',
          points: [at(0, 3), at(40, 2), at(83, 1)],
          format: format,
          look: SeriesLook.accent,
        ),
      ];
      await pump(tester, chart(series: one));
      final area = colors(tester).accent.withValues(alpha: 0.07);
      expect(plotPainter(), paints..path(color: area));
      expect(find.text('3.0'), findsOneWidget);
      expect(find.text('1.0'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('1.0')).style?.fontWeight,
        FontWeight.w600,
      );

      await pump(
        tester,
        chart(
          series: [
            ...one,
            ChartSeries(
              label: 'Series C',
              points: [at(0, 30), at(40, 20), at(83, 10)],
              format: format,
              look: SeriesLook.success,
            ),
          ],
        ),
      );
      expect(plotPainter(), isNot(paints..path(color: area)));
      // Each series' last value, no first values.
      expect(find.text('1.0'), findsOneWidget);
      expect(find.text('10.0'), findsOneWidget);
      expect(find.text('3.0'), findsNothing);
      expect(find.text('30.0'), findsNothing);
    });

    testWidgets('end values that would collide stack, the lower one first', (
      tester,
    ) async {
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: [at(0, 3), at(83, 1)],
              format: (v) => 'a$v',
              look: SeriesLook.accent,
            ),
            ChartSeries(
              label: 'Series C',
              points: [at(0, 3), at(83, 1)],
              format: (v) => 'c$v',
              look: SeriesLook.success,
            ),
          ],
        ),
      );

      final a = tester.getRect(find.text('a1.0'));
      final c = tester.getRect(find.text('c1.0'));
      expect(c.bottom, lessThanOrEqualTo(a.top));
      expect(a.right, moreOrLessEquals(c.right, epsilon: 0.01));
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('leaves room above the plot for the last values, at '
          '${scale}x text', (tester) async {
        await pumpScaled(
          tester,
          scale,
          chart(
            series: [
              ChartSeries(
                label: 'Series A',
                points: [at(0, 1), at(83, 5)],
                format: (v) => 'a$v',
                look: SeriesLook.accent,
              ),
              ChartSeries(
                label: 'Series C',
                points: [at(0, 1), at(83, 5)],
                format: (v) => 'c$v',
                look: SeriesLook.success,
              ),
            ],
          ),
        );

        // Both ends are the highest point and stack above it, clear of the
        // chips.
        final chips = tester.getRect(find.byType(ForgeChip).last).bottom;
        expect(
          tester.getRect(find.text('a5.0')).top,
          greaterThanOrEqualTo(chips),
        );
        expect(
          tester.getRect(find.text('c5.0')).top,
          greaterThanOrEqualTo(chips),
        );
      });
    }

    testWidgets('a series of one entry shows its dot alone, no values', (
      tester,
    ) async {
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: [at(40, 5)],
              format: (v) => 'a$v',
              look: SeriesLook.accent,
            ),
          ],
        ),
      );

      expect(find.text('a5.0'), findsNothing);
      expect(plotPainter(), paints..circle(color: colors(tester).accent));
    });

    testWidgets('a series of one entry beside another counts as a series: no '
        'area, no first value, dotted last values', (tester) async {
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: [at(0, 3), at(40, 2), at(83, 1)],
              format: format,
              look: SeriesLook.accent,
            ),
            ChartSeries(
              label: 'Series C',
              points: [at(40, 5)],
              format: (v) => 'c$v',
              look: SeriesLook.success,
            ),
          ],
        ),
      );

      expect(
        plotPainter(),
        isNot(
          paints..path(color: colors(tester).accent.withValues(alpha: 0.07)),
        ),
      );
      expect(find.text('3.0'), findsNothing);
      expect(find.text('c5.0'), findsNothing);
      final dotted = find.byWidgetPredicate(
        (w) =>
            w is Row &&
            w.children.length == 2 &&
            w.children.last is Text &&
            (w.children.last as Text).data == '1.0',
      );
      expect(dotted, findsOneWidget);
    });

    testWidgets('end values stack only when their labels would collide', (
      tester,
    ) async {
      ChartSeries ends(String name, int lastDay) => ChartSeries(
        label: name,
        points: [at(0, 1), at(lastDay, 3)],
        format: (v) => '$name$v',
        look: name == 'a' ? SeriesLook.accent : SeriesLook.success,
      );

      // Far apart sideways at the same height: side by side.
      await pump(tester, chart(series: [ends('a', 83), ends('c', 5)]));
      expect(
        tester.getRect(find.text('a3.0')).bottom,
        moreOrLessEquals(tester.getRect(find.text('c3.0')).bottom),
      );

      // At the same end: stacked.
      await pump(tester, chart(series: [ends('a', 83), ends('c', 83)]));
      expect(
        tester.getRect(find.text('c3.0')).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('a3.0')).top),
      );
    });

    testWidgets('chips report taps', (tester) async {
      final tapped = <int>[];
      var adds = 0;
      await pump(tester, chart(onSeriesTap: tapped.add, onAdd: () => adds++));

      expect(find.byType(ForgeChip), findsNWidgets(3));
      await tester.tap(find.text('Series B'));
      await tester.tap(find.text('Add'));
      expect(tapped, [1]);
      expect(adds, 1);
    });

    testWidgets('a tap shows each series on the nearest day with an entry', (
      tester,
    ) async {
      await pump(tester, chart());

      final box = plot(tester);
      await tester.tapAt(Offset(box.right - 4, box.bottom - 4));
      await tester.pump();
      expect(find.text('Day 11/16'), findsOneWidget);
      expect(tagText('1.0'), findsOneWidget);
      expect(tagText('30.0'), findsNothing);

      // Day 40 of 84 lies just left of the middle; only Series A has it.
      await tester.tapAt(
        Offset(box.left + box.width * 40.5 / 84, box.center.dy),
      );
      await tester.pump();
      expect(find.text('Day 10/4'), findsOneWidget);
      expect(find.text('2.0'), findsOneWidget);
    });

    testWidgets('a point formatter gets the tapped point with its day', (
      tester,
    ) async {
      final asked = <ChartPoint>[];
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: [at(0, 3), at(83, 1)],
              format: format,
              formatPoint: (point) {
                asked.add(point);
                return 'entry ${point.day.month}/${point.day.day}';
              },
              look: SeriesLook.accent,
            ),
          ],
        ),
      );
      final box = plot(tester);
      await tester.tapAt(Offset(box.right - 4, box.center.dy));
      await tester.pump();
      expect(find.text('entry 11/16'), findsOneWidget);
      expect(asked.last, at(83, 1));
    });

    testWidgets('a target is labelled in its series colour', (tester) async {
      await pump(tester, chart(target: true));
      expect(
        tester.widget<Text>(find.text('Target')).style?.color,
        colors(tester).accent,
      );
    });

    testWidgets('an averaged series shows its legend and its daily value', (
      tester,
    ) async {
      await pump(
        tester,
        chart(
          series: [
            ChartSeries.averaged(
              label: 'Series A',
              points: [at(0, 3), at(83, 1)],
              average: [at(0, 3), at(83, 2)],
              dailyLabel: 'daily value',
              averageLabel: '7-day average',
              format: format,
              look: SeriesLook.accent,
            ),
          ],
        ),
      );
      expect(find.text('daily value'), findsOneWidget);
      expect(find.text('7-day average'), findsOneWidget);

      final box = plot(tester);
      await tester.tapAt(Offset(box.right - 4, box.center.dy));
      await tester.pump();
      expect(find.text('1.0'), findsOneWidget);
    });

    testWidgets('a failed series keeps its chip and retries on its line', (
      tester,
    ) async {
      var retries = 0;
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: [at(0, 3), at(83, 1)],
              format: format,
              look: SeriesLook.accent,
            ),
            ChartSeries.failed(
              label: 'Series B',
              look: SeriesLook.info,
              error: "Couldn't load Series B.",
              retryLabel: 'Retry',
              onRetry: () => retries++,
            ),
          ],
        ),
      );
      expect(find.text('Series B'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text("Couldn't load Series B.")).style?.color,
        colors(tester).danger,
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });

    testWidgets('the locked caption opens', (tester) async {
      var opened = 0;
      await pump(
        tester,
        chart(
          lockedCaption: 'See older results',
          onLockedCaptionTap: () => opened++,
        ),
      );
      expect(find.byType(ForgeIcon), findsWidgets);
      await tester.tap(find.text('See older results'));
      expect(opened, 1);
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.text('See older results'),
                matching: find.byType(InkWell),
              ),
            )
            .height,
        greaterThanOrEqualTo(ForgeTheme.tapMin),
      );
    });

    testWidgets('a line with no points yet draws nothing and taps safely', (
      tester,
    ) async {
      await pump(
        tester,
        chart(
          series: [
            ChartSeries(
              label: 'Series A',
              points: const [],
              format: format,
              look: SeriesLook.accent,
            ),
          ],
        ),
      );
      expect(tester.takeException(), isNull);

      await tester.tapAt(plot(tester).center);
      await tester.pump();
      expect(find.textContaining('Day'), findsNothing);
    });

    Finder plotPaint() => find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter.runtimeType.toString() == '_PlotPainter',
    );

    for (final averaged in [false, true]) {
      testWidgets('a line with one point draws it as a dot '
          '(${averaged ? 'averaged' : 'plain'})', (tester) async {
        await pump(
          tester,
          chart(
            series: [
              if (averaged)
                ChartSeries.averaged(
                  label: 'Series A',
                  points: [at(40, 80)],
                  average: [at(40, 80)],
                  dailyLabel: 'daily value',
                  averageLabel: '7-day average',
                  format: format,
                  look: SeriesLook.accent,
                  target: 75,
                  targetLabel: 'Target',
                )
              else
                ChartSeries(
                  label: 'Series A',
                  points: [at(40, 80)],
                  format: format,
                  look: SeriesLook.accent,
                  target: 75,
                  targetLabel: 'Target',
                ),
            ],
          ),
        );
        expect(plotPaint(), paints..circle(color: colors(tester).accent));
      });
    }

    testWidgets('empty keeps the locked caption', (tester) async {
      var opened = 0;
      await pump(
        tester,
        MultiSeriesChart.empty(
          title: 'Series',
          emptyTitle: 'Nothing in this range',
          message: 'Nothing to show in this range yet.',
          lockedCaption: 'See older results',
          onLockedCaptionTap: () => opened++,
        ),
      );
      expect(find.text('Nothing in this range'), findsOneWidget);
      await tester.tap(find.text('See older results'));
      expect(opened, 1);
    });

    testWidgets('loading shimmers chips, chart and end labels', (tester) async {
      await pump(
        tester,
        const MultiSeriesChart.loading(title: 'Series', detail: '12 weeks'),
      );
      expect(find.byType(SkeletonBar), findsNWidgets(6));
    });

    testWidgets('error retries', (tester) async {
      var retries = 0;
      await pump(
        tester,
        MultiSeriesChart.error(
          title: 'Series',
          errorTitle: "Couldn't load the chart",
          message: 'Check your connection and try again.',
          onRetry: () => retries++,
          retryLabel: 'Retry',
        ),
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });
  });

  group('MultiSeriesChart.shared', () {
    String percent(double v) => '${(v * 100).round()}%';
    ChartPoint week(int i, double value) =>
        (day: DateTime(2025, 8, 25 + i * 7), value: value);

    Widget chart() => MultiSeriesChart.shared(
      title: 'Series',
      detail: '12 weeks',
      series: [
        ChartSeries(
          label: 'Series A',
          points: [for (var i = 0; i < 12; i++) week(i, 0.6 - i * 0.01)],
          format: percent,
          look: SeriesLook.accent,
        ),
        ChartSeries(
          label: 'Series B',
          points: [for (var i = 0; i < 11; i++) week(i, 0.3 - i * 0.01)],
          format: percent,
          look: SeriesLook.info,
        ),
        // Fewer points: the last weeks have no value yet.
        ChartSeries(
          label: 'Series C',
          points: [for (var i = 0; i < 8; i++) week(i, 0.15 - i * 0.01)],
          format: percent,
          look: SeriesLook.success,
        ),
      ],
      gridlines: const [
        (value: 0, label: '0%'),
        (value: 0.25, label: '25%'),
        (value: 0.5, label: '50%'),
      ],
      from: DateTime(2025, 8, 25),
      to: DateTime(2025, 11, 16),
      dateLabel: (day) => 'Week of ${day.month}/${day.day}',
      startLabel: 'Aug 25',
      endLabel: 'Nov 16',
      semanticLabel: 'Three series over 12 weeks',
    );

    Rect plot(WidgetTester tester) =>
        tester.getRect(find.bySemanticsLabel('Three series over 12 weeks'));

    // The gridline labels' column is 40px wide; the lines start after it.
    Rect lines(WidgetTester tester) {
      final box = plot(tester);
      return Rect.fromLTRB(box.left + 40, box.top, box.right, box.bottom);
    }

    testWidgets(
      'a line of one point keeps its plain dot; longer lines end in a '
      'ringed one',
      (tester) async {
        await pump(
          tester,
          MultiSeriesChart.shared(
            title: 'Series',
            series: [
              ChartSeries(
                label: 'Series A',
                points: [week(3, 0.4)],
                format: percent,
                look: SeriesLook.accent,
              ),
              ChartSeries(
                label: 'Series B',
                points: [week(0, 0.2), week(5, 0.3)],
                format: percent,
                look: SeriesLook.info,
              ),
            ],
            gridlines: const [
              (value: 0, label: '0%'),
              (value: 0.5, label: '50%'),
            ],
            from: DateTime(2025, 8, 25),
            to: DateTime(2025, 11, 16),
            dateLabel: (day) => 'Week of ${day.month}/${day.day}',
            startLabel: 'Aug 25',
            endLabel: 'Nov 16',
            semanticLabel: 'Two series over 12 weeks',
          ),
        );
        final plotPaint = find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_PlotPainter',
        );
        // The lone dot, then the end dot's fill and its ring.
        expect(plotPaint, paintsExactlyCountTimes(#drawCircle, 3));
        expect(
          plotPaint,
          paints
            ..circle(color: colors(tester).accent)
            ..circle(color: colors(tester).info),
        );
      },
    );

    testWidgets('the legend above the chart names each series with its '
        'line', (tester) async {
      await pump(tester, chart());

      expect(find.byType(ForgeChip), findsNothing);
      expect(find.byType(SeriesSample), findsNWidgets(3));
      for (final (i, look) in SeriesLook.values.indexed) {
        final label = find.text('Series ${'ABC'[i]}');
        expect(label, findsOneWidget);
        expect(tester.getBottomLeft(label).dy, lessThan(plot(tester).top));
        expect(tester.widget<Text>(label).style?.fontSize, 12);
        expect(
          tester
              .widget<SeriesSample>(
                find.descendant(
                  of: find.ancestor(of: label, matching: find.byType(Row)),
                  matching: find.byType(SeriesSample),
                ),
              )
              .look,
          look,
        );
      }
    });

    testWidgets('gridline labels sit on one scale in a column left of the '
        'lines, the dates under the lines\' ends', (tester) async {
      await pump(tester, chart());

      final box = lines(tester);
      final ys = [
        for (final label in ['50%', '25%', '0%'])
          tester.getCenter(find.text(label)).dy,
      ];
      for (final label in ['50%', '25%', '0%']) {
        expect(tester.getTopRight(find.text(label)).dx, lessThan(box.left));
        expect(
          tester.getTopLeft(find.text(label)).dx,
          moreOrLessEquals(plot(tester).left),
        );
      }
      expect(ys[0], lessThan(ys[1]));
      expect(ys[1], lessThan(ys[2]));
      // Evenly spaced values sit evenly apart.
      expect(ys[2] - ys[1], moreOrLessEquals(ys[1] - ys[0], epsilon: 0.01));
      for (final y in ys) {
        expect(y, inInclusiveRange(box.top, box.bottom));
      }
      expect(
        tester.getTopLeft(find.text('Aug 25')).dx,
        moreOrLessEquals(box.left),
      );
      expect(
        tester.getTopRight(find.text('Nov 16')).dx,
        moreOrLessEquals(box.right),
      );
    });

    testWidgets('a tap shows every series that has a value on the nearest '
        'day', (tester) async {
      await pump(tester, chart());

      final box = lines(tester);
      // Week 1 of 12: every series has it.
      await tester.tapAt(
        Offset(box.left + box.width * 10.5 / 84, box.center.dy),
      );
      await tester.pump();
      expect(find.text('Week of 9/1'), findsOneWidget);
      expect(tagText('59%'), findsOneWidget);
      expect(tagText('29%'), findsOneWidget);
      expect(tagText('14%'), findsOneWidget);

      // The last week: Series B and C end earlier.
      await tester.tapAt(Offset(box.right - 4, box.center.dy));
      await tester.pump();
      expect(find.text('Week of 11/10'), findsOneWidget);
      expect(tagText('49%'), findsOneWidget);
      expect(find.text('Series A'), findsNWidgets(2));
      expect(find.text('Series B'), findsOneWidget);
      expect(find.text('Series C'), findsOneWidget);
    });
  });

  group('Sparkline', () {
    testWidgets('the card opens its page', (tester) async {
      var taps = 0;
      await pump(
        tester,
        Sparkline(
          title: 'Trend',
          onTap: () => taps++,
          figure: '[VALUE]',
          caption: '[DETAIL] · Nov 10',
          values: const [5, 4, 4.5, 3],
          startValue: '5',
          endValue: '3',
          startLabel: '12 weeks ago · [VALUE]',
          endLabel: 'now · [VALUE]',
          semanticLabel: 'Value over the last 12 weeks',
        ),
      );
      await tester.tap(find.text('[VALUE]'));
      expect(taps, 1);
    });

    Widget sparkline() => const Sparkline(
      title: 'Trend',
      onTap: _noop,
      figure: '[VALUE]',
      caption: '[DETAIL]',
      values: [5, 4, 4.5, 3],
      startValue: 'FIRST',
      endValue: 'LAST',
      startLabel: '12 weeks ago',
      endLabel: 'now',
      semanticLabel: 'Value over the last 12 weeks',
    );

    testWidgets('a line of one point shows its dot alone, no values', (
      tester,
    ) async {
      await pump(
        tester,
        const Sparkline(
          title: 'Trend',
          onTap: _noop,
          figure: '[VALUE]',
          caption: '[DETAIL]',
          values: [5],
          startValue: 'FIRST',
          endValue: 'LAST',
          startLabel: 'a',
          endLabel: 'b',
          semanticLabel: 'Value',
        ),
      );

      expect(find.text('FIRST'), findsNothing);
      expect(find.text('LAST'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_SparkPainter',
        ),
        paints..circle(color: colors(tester).accent),
      );
    });

    testWidgets('writes the first and last values above the line, the ends '
        'under it', (tester) async {
      await pump(tester, sparkline());

      final line = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_SparkPainter',
        ),
      );
      final first = tester.getRect(find.text('FIRST'));
      final last = tester.getRect(find.text('LAST'));
      expect(first.left, line.left);
      expect(last.right, lessThan(line.right));
      expect(first.bottom, lessThan(line.center.dy));
      expect(last.bottom, lessThan(line.bottom));
      expect(
        tester.widget<Text>(find.text('FIRST')).style,
        isA<TextStyle>()
            .having((t) => t.fontSize, 'size', 11)
            .having((t) => t.fontWeight, 'weight', FontWeight.w500),
      );
      expect(
        tester.widget<Text>(find.text('LAST')).style,
        isA<TextStyle>()
            .having((t) => t.fontSize, 'size', 11)
            .having((t) => t.fontWeight, 'weight', FontWeight.w600),
      );
      expect(
        tester.getRect(find.text('12 weeks ago')).top,
        greaterThanOrEqualTo(line.bottom),
      );
    });

    testWidgets('draws the area, the 2px line and a ringed end dot of 4.5', (
      tester,
    ) async {
      await pump(tester, sparkline());

      expect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_SparkPainter',
        ),
        paintsLineWithEndDot(
          color: colors(tester).accent,
          surface: colors(tester).surface,
          radius: 4.5,
        ),
      );
    });

    testWidgets('error shows a dash, the message in danger and Retry', (
      tester,
    ) async {
      var retries = 0;
      await pump(
        tester,
        Sparkline.error(
          title: 'Trend',
          message: "Couldn't load the trend",
          onRetry: () => retries++,
          retryLabel: 'Retry',
        ),
      );
      expect(find.text('—'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text("Couldn't load the trend")).style?.color,
        colors(tester).danger,
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
    });

    testWidgets('empty and loading', (tester) async {
      await pump(
        tester,
        const Column(
          children: [
            Sparkline.empty(
              title: 'Trend',
              figure: '[VALUE]',
              message: 'Add one more entry to see the trend',
            ),
            Sparkline.loading(title: 'Trend'),
          ],
        ),
      );
      expect(find.text('Add one more entry to see the trend'), findsOneWidget);
      expect(find.byType(SkeletonBar), findsNWidgets(2));
    });

    testWidgets('the empty box stands alone with its message', (tester) async {
      await pump(
        tester,
        const SparklineEmptyBox(message: 'Add one more entry to see the trend'),
      );
      expect(
        find.descendant(
          of: find.byType(SparklineEmptyBox),
          matching: find.text('Add one more entry to see the trend'),
        ),
        findsOneWidget,
      );
    });
  });

  group('StatTile', () {
    testWidgets('the tile opens its page', (tester) async {
      var taps = 0;
      await pump(
        tester,
        StatTile(
          title: 'Metric A',
          detail: 'This week',
          onTap: () => taps++,
          figure: '95',
          unit: 'min',
          caption: '3 entries',
        ),
      );
      await tester.tap(find.text('95'));
      expect(taps, 1);
    });

    testWidgets('a tile change is coloured by the way that is good', (
      tester,
    ) async {
      await pump(
        tester,
        Column(
          children: [
            StatTile(
              title: 'Metric A',
              onTap: () {},
              figure: '138.5',
              unit: '[UNIT]',
              change: '+5 [UNIT] in 4 weeks',
              changeIsGood: true,
            ),
            StatTile(
              title: 'Metric B',
              onTap: () {},
              figure: '92.5',
              unit: '[UNIT]',
              change: '-2.5 [UNIT] in 3 weeks',
              changeIsGood: false,
            ),
          ],
        ),
      );
      final c = colors(tester);
      final up = tester.widget<Text>(find.text('+5 [UNIT] in 4 weeks'));
      expect(up.style?.color, c.success);
      expect(
        up.style?.fontFamily,
        ForgeStyle.of(tester.element(find.byType(StatTile).first))
            .data
            .fontFamily,
      );
      // A true minus sign, not a hyphen.
      expect(
        tester.widget<Text>(find.text('−2.5 [UNIT] in 3 weeks')).style?.color,
        c.danger,
      );
    });

    testWidgets('the figure form is not a tap target', (tester) async {
      await pump(
        tester,
        const StatTile.figure(
          figure: '5.2',
          unit: '[UNIT]',
          caption: '[DETAIL]',
        ),
      );
      expect(find.byType(InkWell), findsNothing);
      expect(find.byType(ForgeIcon), findsNothing);
    });

    testWidgets('a compact change is coloured by the way that is good', (
      tester,
    ) async {
      await pump(
        tester,
        const Column(
          children: [
            StatTile.compact(
              label: 'Value A',
              figure: '82.4 [UNIT]',
              change: '-1.7',
              changeIsGood: true,
            ),
            StatTile.compact(
              label: 'Value C',
              figure: '105 [UNIT]',
              change: '+1.0',
              changeIsGood: false,
            ),
          ],
        ),
      );
      final c = colors(tester);
      // A true minus sign, not a hyphen.
      expect(tester.widget<Text>(find.text('−1.7')).style?.color, c.success);
      expect(tester.widget<Text>(find.text('+1.0')).style?.color, c.danger);
    });

    testWidgets('a compact change with no good way is ink-muted', (
      tester,
    ) async {
      await pump(
        tester,
        const StatTile.compact(label: 'Value A', figure: '1', change: '+1.0'),
      );
      expect(
        tester.widget<Text>(find.text('+1.0')).style?.color,
        colors(tester).inkMuted,
      );
    });

    testWidgets('a compact tile without a change has no change line', (
      tester,
    ) async {
      await pump(tester, const StatTile.compact(label: 'Value A', figure: '—'));
      final lines = find.descendant(
        of: find.byType(StatTile),
        matching: find.byType(Text),
      );
      expect(lines, findsNWidgets(2));
    });

    testWidgets('compact and change loading shimmer two bars each', (
      tester,
    ) async {
      await pump(
        tester,
        const Column(
          children: [StatTile.compactLoading(), StatTile.changeLoading()],
        ),
      );
      expect(find.byType(SkeletonBar), findsNWidgets(4));
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('the change form writes old to new under it', (tester) async {
      await pump(
        tester,
        const StatTile.change(
          label: 'Value A',
          change: '-1.7',
          fromTo: '84.1 → 82.4 [UNIT]',
        ),
      );
      expect(find.text('−1.7'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('84.1 → 82.4 [UNIT]')).style?.color,
        colors(tester).inkMuted,
      );
    });

    testWidgets('error retries without opening the tile', (tester) async {
      var taps = 0;
      var retries = 0;
      await pump(
        tester,
        StatTile.error(
          title: 'Metric A',
          onTap: () => taps++,
          message: "Couldn't load",
          onRetry: () => retries++,
          retryLabel: 'Retry',
        ),
      );
      await tester.tap(find.text('Retry'));
      expect(retries, 1);
      expect(taps, 0);
    });

    testWidgets('loading and empty keep the title row', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            StatTile.loading(title: 'Metric A', onTap: () {}),
            StatTile.empty(
              title: 'Metric B',
              onTap: () {},
              message: 'Nothing yet',
            ),
          ],
        ),
      );
      expect(find.byType(SkeletonBar), findsNWidgets(2));
      expect(find.text('Metric B'), findsOneWidget);
      expect(find.text('Nothing yet'), findsOneWidget);
      // An empty tile draws no figure, not even a dash.
      expect(find.text('—'), findsNothing);
    });

    testWidgets('an empty tile with an action runs it, not its tap', (
      tester,
    ) async {
      var actions = 0;
      var taps = 0;
      await pump(
        tester,
        StatTile.empty(
          title: 'Metric B',
          onTap: () => taps++,
          message: 'Nothing yet',
          actionLabel: 'Add one',
          onAction: () => actions++,
        ),
      );
      await tester.tap(find.text('Add one'));
      expect(actions, 1);
      expect(taps, 0);
    });
  });

  group('value labels clear the lines', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Chart.line, two points rising, at ${scale}x text', (
        tester,
      ) async {
        await pumpScaled(
          tester,
          scale,
          const Chart.line(
            title: 'Value',
            values: [135.5, 142],
            pointLabel: _pointLabel,
            startValue: '135.5 kg',
            endValue: '142 kg',
            startLabel: 'a',
            endLabel: 'b',
            semanticLabel: 'Value',
          ),
        );

        final box = tester.getRect(find.bySemanticsLabel('Value'));
        final xs = spreadX(2, 6, box.width - 6);
        final points = [
          box.topLeft + Offset(xs[0], scaleY(135.5, 135.5, 142, 6, 144)),
          box.topLeft + Offset(xs[1], scaleY(142, 135.5, 142, 6, 144)),
        ];
        final first = tester.getRect(find.text('135.5 kg'));
        final last = tester.getRect(find.text('142 kg'));
        expect(linesCross([points], first), isFalse);
        expect(linesCross([points], last), isFalse);
        expect(first.bottom, lessThan(points[0].dy));
        expect(first.left, box.left);
        expect(last.right, moreOrLessEquals(points[1].dx, epsilon: 0.01));
        // The lifted label still stands under the title.
        expect(
          first.top,
          greaterThanOrEqualTo(tester.getRect(find.text('Value')).bottom),
        );
      });
    }

    testWidgets('Chart.line with a target, the last label clears its dashes', (
      tester,
    ) async {
      await pump(
        tester,
        const Chart.line(
          title: 'Value',
          values: [5, 4, 3, 2],
          pointLabel: _pointLabel,
          target: 2.4,
          startValue: '5',
          endValue: '2',
          startLabel: 'a',
          endLabel: 'b',
          semanticLabel: 'Value',
        ),
      );

      final box = tester.getRect(find.bySemanticsLabel('Value'));
      final y = box.top + scaleY(2.4, 2, 5, 6, 144);
      final target = [Offset(box.left, y), Offset(box.right, y)];
      expect(linesCross([target], tester.getRect(find.text('2'))), isFalse);
    });

    testWidgets('Sparkline: a steep fall to the last point clears the last '
        'value', (tester) async {
      final values = [for (var i = 0; i < 30; i++) 83.0]..[29] = 70;
      await pump(
        tester,
        Sparkline(
          title: 'Trend',
          onTap: _noop,
          figure: '[VALUE]',
          caption: 'c',
          values: values,
          startValue: '83',
          endValue: '70',
          startLabel: 'a',
          endLabel: 'b',
          semanticLabel: 'Trend',
        ),
      );

      final box = tester.getRect(
        find.byWidgetPredicate(
          (w) =>
              w is CustomPaint &&
              w.painter.runtimeType.toString() == '_SparkPainter',
        ),
      );
      final xs = spreadX(30, 4, box.width - 4);
      final line = [
        for (final (i, v) in values.indexed)
          box.topLeft + Offset(xs[i], scaleY(v, 70, 83, 11, box.height - 11)),
      ];
      expect(linesCross([line], tester.getRect(find.text('70'))), isFalse);
    });

    testWidgets('MultiSeriesChart: the average and the dashed line both '
        'write their last value, clear of every line', (tester) async {
      final from = DateTime(2025, 11, 3);
      final to = DateTime(2025, 11, 16);
      ChartPoint at(int d, double v) =>
          (day: DateTime(2025, 11, 3 + d), value: v);
      // Both end two days before the axis does.
      final daily = [
        for (var d = 0; d <= 11; d++)
          at(d, 80 - d * 0.25 + (d.isEven ? 0.4 : 0)),
      ];
      final average = [for (var d = 0; d <= 11; d++) at(d, 80.5 - d * 0.2)];
      final fat = [at(0, 21), at(3, 20.5), at(7, 20.8), at(11, 19.2)];
      await pump(
        tester,
        MultiSeriesChart(
          title: 'Series',
          series: [
            ChartSeries.averaged(
              label: 'Weight',
              points: daily,
              average: average,
              dailyLabel: 'Daily',
              averageLabel: 'Average',
              format: (v) => '${v.toStringAsFixed(1)} kg',
              look: SeriesLook.accent,
            ),
            ChartSeries(
              label: 'Body fat',
              points: fat,
              format: (v) => '${v.toStringAsFixed(1)} %',
              look: SeriesLook.info,
            ),
          ],
          from: from,
          to: to,
          dateLabel: (d) => '${d.day}',
          startLabel: 'a',
          endLabel: 'b',
          onSeriesTap: (_) {},
          addLabel: 'Add',
          onAdd: () {},
          semanticLabel: 'Series',
        ),
      );

      final box = tester.getRect(find.bySemanticsLabel('Series'));
      final dayWidth = box.width / 14;
      Offset place(ChartPoint p, List<ChartPoint> own, List<ChartPoint> all) {
        final values = all.map((e) => e.value);
        final min = values.reduce((a, b) => a < b ? a : b);
        final max = values.reduce((a, b) => a > b ? a : b);
        return box.topLeft +
            Offset(
              dayWidth * (p.day.day - 3 + 0.5),
              scaleY(p.value, min, max, 16, 108),
            );
      }

      List<Offset> trace(List<ChartPoint> points, List<ChartPoint> all) => [
        for (final p in points) place(p, points, all),
      ];
      final lines = [
        trace(daily, [...daily, ...average]),
        trace(average, [...daily, ...average]),
        trace(fat, fat),
      ];

      Finder label(String text) => find.byWidgetPredicate(
        (w) =>
            w is Row &&
            w.children.length == 2 &&
            w.children.last is Text &&
            (w.children.last as Text).data == text,
      );
      final endX = box.left + dayWidth * (11 + 0.5);
      for (final text in ['78.3 kg', '19.2 %']) {
        expect(label(text), findsOneWidget, reason: text);
        final row = tester.getRect(label(text));
        final words = tester.getRect(find.text(text));
        // The dot sits right before its text, the pair ending at the line's end.
        expect(row.right, moreOrLessEquals(endX, epsilon: 0.01));
        expect(words.right, moreOrLessEquals(endX, epsilon: 0.01));
        expect(row.left, lessThan(words.left));
        expect(linesCross(lines, row), isFalse, reason: text);
      }
    });
  });

  testWidgets('a chart runs left to right in right-to-left text', (
    tester,
  ) async {
    await pump(
      tester,
      const Directionality(
        textDirection: TextDirection.rtl,
        child: ChartEndLabels(start: 'Mon', end: 'Sun', size: 10),
      ),
    );
    expect(
      tester.getCenter(find.text('Mon')).dx,
      lessThan(tester.getCenter(find.text('Sun')).dx),
    );
  });
}
