import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  /// [child] as a page body on a [width] x 600 screen with [padding] as its
  /// safe area.
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    required double width,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = Size(width, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(size: Size(width, 600), padding: padding),
          child: Scaffold(body: child),
        ),
      ),
    );
  }

  const content = Key('content');
  Rect contentRect(WidgetTester tester) => tester.getRect(find.byKey(content));

  group('PageBody', () {
    testWidgets('keeps out of the side safe area on a phone', (tester) async {
      await pump(
        tester,
        const PageBody(child: SizedBox.expand(key: content)),
        width: 466,
        padding: const EdgeInsets.only(right: 84),
      );

      expect(contentRect(tester).left, 0);
      expect(contentRect(tester).right, 466 - 84);
    });

    testWidgets('centres at its widest on the page, clear of the safe area', (
      tester,
    ) async {
      await pump(
        tester,
        const PageBody(child: SizedBox.expand(key: content)),
        width: 951,
        padding: const EdgeInsets.only(right: 84),
      );

      // (951 - 600) / 2 = 175.5 on each side, more than the 84 inset.
      expect(contentRect(tester).left, 175.5);
      expect(contentRect(tester).width, PageBody.maxWidth);
    });

    testWidgets('a wide body takes more room', (tester) async {
      await pump(
        tester,
        const PageBody(wide: true, child: SizedBox.expand(key: content)),
        width: 951,
        padding: const EdgeInsets.only(right: 84),
      );

      expect(contentRect(tester).left, 0);
      expect(contentRect(tester).right, 951 - 84);
    });

    testWidgets('takes the side safe area from its content', (tester) async {
      late EdgeInsets inside;
      await pump(
        tester,
        PageBody(
          child: Builder(
            builder: (context) {
              inside = MediaQuery.paddingOf(context);
              return const SizedBox.expand();
            },
          ),
        ),
        width: 466,
        padding: const EdgeInsets.only(top: 20, right: 84),
      );

      expect(inside, const EdgeInsets.only(top: 20));
    });
  });

  group('CardColumns', () {
    Widget card(int i, double height) =>
        SizedBox(key: ValueKey(i), height: height);
    Rect cardRect(WidgetTester tester, int i) =>
        tester.getRect(find.byKey(ValueKey(i)));

    Widget columns() => SingleChildScrollView(
      child: CardColumns(
        spacing: 10,
        children: [card(0, 100), card(1, 300), card(2, 50), card(3, 40)],
      ),
    );

    testWidgets('stacks the cards in order on a narrow page', (tester) async {
      await pump(tester, columns(), width: 400);

      expect(cardRect(tester, 0).top, 0);
      expect(cardRect(tester, 1).top, 110);
      expect(cardRect(tester, 2).top, 420);
      expect(cardRect(tester, 3).top, 480);
      expect(cardRect(tester, 3).width, 400);
    });

    testWidgets('puts each card under the shorter column on a wide page', (
      tester,
    ) async {
      await pump(tester, columns(), width: 810);

      // Columns of (810 - 10) / 2 = 400.
      expect(cardRect(tester, 0), const Rect.fromLTWH(0, 0, 400, 100));
      expect(cardRect(tester, 1), const Rect.fromLTWH(410, 0, 400, 300));
      expect(cardRect(tester, 2), const Rect.fromLTWH(0, 110, 400, 50));
      expect(cardRect(tester, 3), const Rect.fromLTWH(0, 170, 400, 40));
      expect(tester.getSize(find.byType(CardColumns)).height, 300);
    });

    testWidgets('a tap reaches a card in the second column', (tester) async {
      var tapped = false;
      await pump(
        tester,
        CardColumns(
          children: [
            const SizedBox(height: 100),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => tapped = true,
              child: const SizedBox(key: content, height: 100),
            ),
          ],
        ),
        width: 810,
      );

      await tester.tap(find.byKey(content));
      expect(tapped, isTrue);
    });
  });
}
