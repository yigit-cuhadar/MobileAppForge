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
}
