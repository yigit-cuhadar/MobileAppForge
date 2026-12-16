import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  const fills = BandBarFills(
    below: Color(0xFF000001),
    within: Color(0xFF000002),
    above: Color(0xFF000003),
  );

  Future<Color?> fillOf(
    WidgetTester tester,
    double value, {
    BandBarFills? fills,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: BandBar(
            label: 'Item title',
            valueLabel: '[VALUE]',
            value: value,
            low: 0.4,
            high: 0.8,
            fills: fills,
          ),
        ),
      ),
    );
    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(BandBar),
        matching: find.byType(DecoratedBox),
      ),
    );
    return (boxes.elementAt(1).decoration as BoxDecoration).color;
  }

  testWidgets('takes the app fill for each place of the value', (tester) async {
    expect(await fillOf(tester, 0.2, fills: fills), fills.below);
    expect(await fillOf(tester, 0.6, fills: fills), fills.within);
    expect(await fillOf(tester, 0.9, fills: fills), fills.above);
  });

  testWidgets('without fills, accent within and danger above', (tester) async {
    final colors = ForgeTheme.light().extension<ForgeStyle>()!.colors;

    expect(await fillOf(tester, 0.6), colors.accent);
    expect(await fillOf(tester, 0.9), colors.danger);
  });

  testWidgets('solid: the lighter tone behind the full colour', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 400,
            child: BandBar(
              label: 'Item title',
              valueLabel: '[VALUE]',
              value: 0.6,
              solid: 0.25,
              low: 0.4,
              high: 0.8,
              fills: fills,
            ),
          ),
        ),
      ),
    );
    final boxes = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(BandBar),
            matching: find.byType(DecoratedBox),
          ),
        )
        .toList();
    expect(boxes, hasLength(3));
    Color? colorOf(int i) => (boxes[i].decoration as BoxDecoration).color;
    expect(colorOf(1), fills.within.withValues(alpha: BandBar.lightOpacity));
    expect(colorOf(2), fills.within);
    final widths = tester
        .widgetList<Positioned>(
          find.descendant(
            of: find.byType(BandBar),
            matching: find.byType(Positioned),
          ),
        )
        .map((p) => p.width)
        .whereType<double>()
        .toList();
    expect(widths, containsAllInOrder([240, 100]));
  });

  testWidgets('right to left, the fill and ticks start at the right', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                child: BandBar(
                  label: 'Item title',
                  valueLabel: '[VALUE]',
                  value: 0.6,
                  solid: 0.25,
                  low: 0.4,
                  high: 0.8,
                  fills: fills,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final boxes = find.descendant(
      of: find.byType(BandBar),
      matching: find.byType(DecoratedBox),
    );
    final colors = ForgeStyle.of(tester.element(find.byType(BandBar))).colors;
    final ticks = find.descendant(
      of: find.byType(BandBar),
      matching: find.byWidgetPredicate(
        (w) => w is Container && w.color == colors.lineStrong,
      ),
    );

    expect(tester.getRect(boxes.at(1)).left, 400 - 240);
    expect(tester.getRect(boxes.at(2)).left, 400 - 100);
    expect(tester.getRect(boxes.at(2)).right, 400);
    expect(tester.getRect(ticks.at(0)).right, 400 - 160);
    expect(tester.getRect(ticks.at(1)).right, 400 - 320);
  });

  testWidgets('the compact form keeps its ticks under 13/11px labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: BandBar.compact(
            label: 'Item title',
            valueLabel: '[VALUE]',
            value: 0.5,
            low: 0.4,
            high: 0.8,
          ),
        ),
      ),
    );
    final colors = ForgeStyle.of(tester.element(find.byType(BandBar))).colors;
    final ticks = tester.widgetList<Container>(
      find.descendant(
        of: find.byType(BandBar),
        matching: find.byWidgetPredicate(
          (w) => w is Container && w.color == colors.lineStrong,
        ),
      ),
    );

    expect(ticks, hasLength(2));
    expect(tester.widget<Text>(find.text('Item title')).style!.fontSize, 13);
    expect(tester.widget<Text>(find.text('[VALUE]')).style!.fontSize, 11);
    final label = tester.getRect(find.text('Item title'));
    final track = tester.getRect(
      find
          .descendant(of: find.byType(BandBar), matching: find.byType(Stack))
          .first,
    );
    expect(track.top - label.bottom, Gap.xs);
  });

  testWidgets('a muted bar has its label in ink-muted', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: BandBar(
            label: 'Item title',
            valueLabel: '0 [UNIT]',
            value: 0,
            low: 0.4,
            high: 0.8,
            muted: true,
          ),
        ),
      ),
    );
    final colors = ForgeStyle.of(tester.element(find.byType(Scaffold))).colors;
    expect(
      tester.widget<Text>(find.text('Item title')).style?.color,
      colors.inkMuted,
    );
  });

  testWidgets('a label and figure that no longer fit one line stack', (
    tester,
  ) async {
    Future<void> pumpAt(double scale, double width) => tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SizedBox(
              width: width,
              child: const BandBar(
                label: 'Hamstrings',
                valueLabel: '17 sets · 12 + 10 assisting',
                value: 0.6,
                low: 0.5,
                high: 1,
              ),
            ),
          ),
        ),
      ),
    );

    await pumpAt(1, 600);
    final label = find.text('Hamstrings');
    final value = find.text('17 sets · 12 + 10 assisting');
    expect(
      tester.getTopLeft(value).dx,
      greaterThan(tester.getTopLeft(label).dx),
    );

    await pumpAt(2, 200);
    expect(
      tester.getTopLeft(value).dy,
      greaterThan(tester.getTopLeft(label).dy),
    );
    expect(tester.getTopLeft(value).dx, tester.getTopLeft(label).dx);
    expect(tester.takeException(), isNull);
  });
}
