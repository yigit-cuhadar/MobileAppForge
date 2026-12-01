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

  testWidgets('a title widget takes the detail\'s place; the tile still taps', (
    tester,
  ) async {
    var picked = 0, opened = 0;
    await pump(
      tester,
      StatTile(
        title: 'Metric A',
        titleTrailing: ForgeChip.menu(
          label: 'Item A',
          onPressed: () => picked++,
        ),
        onTap: () => opened++,
        figure: '104',
        caption: 'First estimate',
      ),
    );

    await tester.tap(find.text('Item A'));
    expect(picked, 1);
    expect(opened, 0);
    await tester.tap(find.text('104'));
    expect(opened, 1);
  });

  test('a detail and a title widget are not both', () {
    expect(
      () => StatTile(
        title: 'Metric A',
        detail: 'Today',
        titleTrailing: const SizedBox(),
        onTap: () {},
        figure: '1',
        caption: 'c',
      ),
      throwsAssertionError,
    );
  });
}
