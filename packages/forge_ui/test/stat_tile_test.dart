import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, StatTile tile) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(body: tile),
    ),
  );

  testWidgets('a subtitle sits under the title; it and the tile tap apart', (
    tester,
  ) async {
    var picked = 0, opened = 0;
    await pump(
      tester,
      StatTile(
        title: 'Metric A',
        subtitle: InkWell(onTap: () => picked++, child: const Text('Item A')),
        onTap: () => opened++,
        figure: '104',
        caption: 'First estimate',
      ),
    );

    expect(
      tester.getTopLeft(find.text('Item A')).dy,
      greaterThan(tester.getBottomLeft(find.text('Metric A')).dy),
    );
    expect(
      tester.getTopLeft(find.text('104')).dy,
      greaterThan(tester.getBottomLeft(find.text('Item A')).dy),
    );
    await tester.tap(find.text('Item A'));
    expect(picked, 1);
    expect(opened, 0);
    await tester.tap(find.text('104'));
    expect(opened, 1);
  });

  testWidgets('a tile without onTap has no chevron and no ink', (tester) async {
    await pump(
      tester,
      const StatTile(title: 'Metric A', figure: '104', caption: 'Sample'),
    );

    expect(find.byType(ForgeIcon), findsNothing);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('the lead form draws its trend once it has two values', (
    tester,
  ) async {
    await pump(
      tester,
      const StatTile.lead(
        label: 'Metric A',
        figure: '104',
        unit: '[UNIT]',
        trend: [100],
      ),
    );
    expect(find.byType(UnitFigure), findsOneWidget);
    expect(find.byType(TrendLine), findsNothing);

    await pump(
      tester,
      const StatTile.lead(
        label: 'Metric A',
        figure: '104',
        unit: '[UNIT]',
        trend: [100, 104],
      ),
    );
    expect(find.byType(TrendLine), findsOneWidget);
  });

  testWidgets('a fact too long for its tile scales down on one line', (
    tester,
  ) async {
    const value = '100 [UNIT] × 5 at a long sample value';
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 120,
              child: StatTile.fact(label: 'Metric A', value: value),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    // The line keeps its one-line size and the box scales it to fit.
    expect(tester.getSize(find.text(value)).width, greaterThan(120));
    expect(tester.getSize(find.byType(FittedBox)).width, lessThan(120));
  });
}
