import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, ForgeTag tag) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      home: Scaffold(body: Center(child: tag)),
    ),
  );

  testWidgets('is 22px tall with its label', (tester) async {
    await pump(tester, const ForgeTag('Custom'));

    expect(tester.getSize(find.byType(ForgeTag)).height, ForgeTag.height);
    expect(find.text('Custom'), findsOneWidget);
  });

  testWidgets('only the premium tag carries a lock', (tester) async {
    final lock = find.byWidgetPredicate(
      (w) => w is ForgeIcon && w.icon == ForgeIcons.lock,
    );
    for (final kind in ForgeTagKind.values) {
      await pump(tester, ForgeTag('Label', kind: kind));

      expect(
        lock,
        kind == ForgeTagKind.premium ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets('a long label ends in an ellipsis in a tight row', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 80,
              child: Row(
                children: [
                  Flexible(child: ForgeTag('A label far too long to fit')),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ForgeTag)).width, 80);
  });

  testWidgets('an icon sits before the label', (tester) async {
    await pump(
      tester,
      const ForgeTag(
        'record',
        kind: ForgeTagKind.record,
        icon: ForgeIcons.emojiEvents,
      ),
    );

    final icon = find.byWidgetPredicate(
      (w) => w is ForgeIcon && w.icon == ForgeIcons.emojiEvents,
    );
    expect(
      tester.getCenter(icon).dx,
      lessThan(tester.getCenter(find.text('record')).dx),
    );
  });

  testWidgets('the strong tag is filled accent with an on-accent label', (
    tester,
  ) async {
    await pump(tester, const ForgeTag('Label', kind: ForgeTagKind.strong));

    final colors = ForgeTheme.light().extension<ForgeStyle>()!.colors;
    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ForgeTag),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((box.decoration! as BoxDecoration).color, colors.accent);
    expect(
      tester.widget<Text>(find.text('Label')).style!.color,
      colors.onAccent,
    );
    expect(find.byType(ForgeIcon), findsNothing);
  });

  testWidgets('the plain tag has no fill and an ink-muted label', (
    tester,
  ) async {
    await pump(tester, const ForgeTag('Label', kind: ForgeTagKind.plain));

    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(ForgeTag),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((box.decoration! as BoxDecoration).color, isNull);
    expect(
      tester.widget<Text>(find.text('Label')).style!.color,
      ForgeTheme.light().extension<ForgeStyle>()!.colors.inkMuted,
    );
  });

  group('ChangeTag', () {
    final colors = ForgeTheme.light().extension<ForgeStyle>()!.colors;

    Future<(Color?, Color?)> paint(WidgetTester tester, bool? isGood) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          home: Scaffold(
            body: Center(child: ChangeTag('-0.6 in 2 weeks', isGood: isGood)),
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(ChangeTag),
          matching: find.byType(DecoratedBox),
        ),
      );
      return (
        (box.decoration as BoxDecoration).color,
        tester.widget<Text>(find.text('-0.6 in 2 weeks')).style!.color,
      );
    }

    testWidgets('a good change is tinted success, a bad one danger', (
      tester,
    ) async {
      final (goodFill, goodInk) = await paint(tester, true);
      final (badFill, badInk) = await paint(tester, false);

      expect(goodFill, Color.lerp(colors.surface, colors.success, 0.14));
      expect(goodInk, Color.lerp(colors.ink, colors.success, 0.7));
      expect(badFill, Color.lerp(colors.surface, colors.danger, 0.14));
      expect(badInk, Color.lerp(colors.ink, colors.danger, 0.7));
    });

    testWidgets('a change neither way is neutral', (tester) async {
      expect(await paint(tester, null), (
        colors.surfaceSunken,
        colors.inkMuted,
      ));
    });
  });
}
