import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  IntroSlide slide(String title) =>
      IntroSlide(visual: const SizedBox(), title: title, body: 'Body');

  Future<List<String>> pump(
    WidgetTester tester,
    List<IntroSlide> slides,
  ) async {
    final taps = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: IntroCarousel(
            slides: slides,
            nextLabel: 'Next',
            doneLabel: 'Done',
            onDone: () => taps.add('done'),
          ),
        ),
      ),
    );
    return taps;
  }

  Finder dots() =>
      find.byWidgetPredicate((w) => w.runtimeType.toString() == '_PageDots');

  testWidgets('Next steps through the slides; the last calls onDone', (
    tester,
  ) async {
    final taps = await pump(tester, [slide('One'), slide('Two')]);
    expect(find.text('One'), findsOneWidget);
    expect(dots(), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(taps, isEmpty);

    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(taps, ['done']);
  });

  testWidgets('a swipe moves the page and the button follows', (tester) async {
    final taps = await pump(tester, [slide('One'), slide('Two')]);
    await tester.fling(find.text('One'), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);

    await tester.fling(find.text('Two'), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Next'), findsOneWidget);
    expect(taps, isEmpty);
  });

  testWidgets('one slide: no dots and the button is done', (tester) async {
    final taps = await pump(tester, [slide('Only')]);
    expect(dots(), findsNothing);
    await tester.tap(find.text('Done'));
    expect(taps, ['done']);
  });

  testWidgets('a slide stages its visual, answer chip and steps', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: IntroSlide(
            visual: Text('[VISUAL]'),
            answer: 'You said: [ANSWER]',
            title: 'Title',
            steps: [
              (title: 'First', detail: 'One'),
              (title: 'Second', detail: 'Two'),
            ],
          ),
        ),
      ),
    );

    expect(
      find.descendant(
        of: find.byType(HeroStage),
        matching: find.text('[VISUAL]'),
      ),
      findsOneWidget,
    );
    // Decorative without a label.
    expect(find.bySemanticsLabel('[VISUAL]'), findsNothing);
    expect(find.text('You said: [ANSWER]'), findsOneWidget);
    expect(
      tester.getRect(find.text('First')).top,
      lessThan(tester.getRect(find.text('Second')).top),
    );
    semantics.dispose();
  });

  testWidgets('a visual label makes the visual an image', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: IntroSlide(
            visual: SizedBox.expand(),
            visualLabel: '[WHAT IT SHOWS]',
            title: 'Title',
            body: 'Body',
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('[WHAT IT SHOWS]')),
      matchesSemantics(label: '[WHAT IT SHOWS]', isImage: true),
    );
    semantics.dispose();
  });
}
