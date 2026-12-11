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

  testWidgets('pictured gives each a picture, a title, a line and a tag', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(
      tester,
      const BenefitList.pictured([
        (
          picture: Text('[PICTURE]'),
          title: 'One',
          detail: 'Does one thing',
          tag: 'You said: [ANSWER]',
        ),
        (picture: SizedBox(), title: 'Two', detail: 'Does another', tag: null),
      ]),
    );

    expect(find.text('Does another'), findsOneWidget);
    expect(find.text('You said: [ANSWER]'), findsOneWidget);
    // The picture is decorative: the row reads as its text alone.
    expect(
      tester.getSemantics(find.text('One')),
      matchesSemantics(label: 'One\nDoes one thing\nYou said: [ANSWER]'),
    );
    semantics.dispose();
  });
}
