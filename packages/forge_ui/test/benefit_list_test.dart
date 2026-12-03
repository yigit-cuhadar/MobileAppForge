import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  const tabular = FontFeature.tabularFigures();

  Future<void> pump(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('numbered marks each line with its number in tabular figures', (
    tester,
  ) async {
    await pump(tester, const BenefitList.numbered(['One', 'Two', 'Three']));

    final style = ForgeStyle.of(tester.element(find.byType(BenefitList)));
    for (final n in ['1', '2', '3']) {
      final number = tester.widget<Text>(find.text(n));
      expect(number.style!.fontFeatures, contains(tabular));
      expect(number.style!.fontWeight, style.data.fontWeight);
      expect(number.style!.color, style.colors.onAccentSoft);
    }
    expect(find.byType(ForgeIcon), findsNothing);
  });

  testWidgets('danger tints the numbers and a line ends with its trailing', (
    tester,
  ) async {
    await pump(
      tester,
      const BenefitList.numbered(
        ['One', 'Two'],
        danger: true,
        trailing: {1: Text('Watch')},
      ),
    );

    final colors = ForgeStyle.of(tester.element(find.byType(BenefitList)))
        .colors;
    expect(
      tester.widget<Text>(find.text('1')).style!.color,
      Color.lerp(colors.ink, colors.danger, 0.7),
    );
    expect(find.text('Watch'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Watch')).dx,
      greaterThan(tester.getTopRight(find.text('Two')).dx),
    );
  });

  testWidgets('checked marks each line with a success check', (tester) async {
    await pump(tester, const BenefitList.checked(['One', 'Two']));

    final colors = ForgeStyle.of(tester.element(find.byType(BenefitList)))
        .colors;
    final checks = tester.widgetList<ForgeIcon>(find.byType(ForgeIcon));
    expect(checks, hasLength(2));
    expect(checks.every((c) => c.color == colors.success), isTrue);
    expect(find.text('1'), findsNothing);
  });

  testWidgets('described gives each an icon tile, a title and a line', (
    tester,
  ) async {
    await pump(
      tester,
      const BenefitList.described([
        (icon: ForgeIcons.star, title: 'One', detail: 'Does one thing'),
        (icon: ForgeIcons.check, title: 'Two', detail: 'Does another'),
      ]),
    );

    expect(find.byType(ForgeIcon), findsNWidgets(2));
    expect(find.text('One'), findsOneWidget);
    expect(find.text('Does another'), findsOneWidget);
  });

  testWidgets('described without a line is one compact row', (tester) async {
    await pump(
      tester,
      const BenefitList.described([
        (icon: ForgeIcons.star, title: 'One', detail: null),
        (icon: ForgeIcons.check, title: 'Two', detail: 'Does another'),
      ]),
    );

    final compact = tester.getSize(
      find.ancestor(of: find.text('One'), matching: find.byType(Row)).first,
    );
    final full = tester.getSize(
      find.ancestor(of: find.text('Two'), matching: find.byType(Row)).first,
    );
    expect(compact.height, lessThan(full.height));
    expect(
      tester.getCenter(find.text('One')).dy,
      tester.getCenter(find.byType(ForgeIcon).first).dy,
    );
    expect(find.byType(ForgeIcon), findsNWidgets(2));
  });

  testWidgets('compact rows are 28 tall and 4 apart', (tester) async {
    await pump(
      tester,
      const BenefitList.described([
        (icon: ForgeIcons.star, title: 'One', detail: null),
        (icon: ForgeIcons.check, title: 'Two', detail: null),
      ]),
    );

    final rows = find.byType(Row);
    final first = tester.getRect(rows.at(0));
    final second = tester.getRect(rows.at(1));
    expect(first.height, 28);
    expect(second.top - first.bottom, 4);
  });
}
