import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  const duration = Duration(seconds: 3);

  Widget page(
    VoidCallback onDone, {
    bool reducedMotion = false,
    List<double>? drawn,
  }) => MaterialApp(
    theme: ForgeTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: Scaffold(
        body: ProgressChecklist(
          eyebrow: (percent) => 'Preparing · $percent%',
          title: 'Preparing',
          visual: (context, progress) {
            drawn?.add(progress);
            return const SizedBox();
          },
          items: const [
            (caption: 'One', title: 'First'),
            (caption: 'Two', title: 'Second'),
            (caption: 'Three', title: 'Third'),
          ],
          duration: duration,
          onDone: onDone,
        ),
      ),
    ),
  );

  int ticked(WidgetTester tester) => tester
      .widgetList<Opacity>(find.byType(Opacity))
      .where((o) => o.opacity == 1)
      .length;

  testWidgets('calls onDone once, when the duration is over', (tester) async {
    var done = 0;
    await tester.pumpWidget(page(() => done++));
    await tester.pump(duration - const Duration(milliseconds: 100));
    expect(done, 0);

    await tester.pump(const Duration(milliseconds: 200));
    expect(done, 1);
    expect(find.text('Preparing · 100%'), findsOneWidget);

    await tester.pumpWidget(page(() => done++));
    await tester.pump(duration);
    expect(done, 1);
  });

  testWidgets('items tick one after another as the visual fills', (
    tester,
  ) async {
    final drawn = <double>[];
    await tester.pumpWidget(page(() {}, drawn: drawn));
    expect(ticked(tester), 0);
    expect(find.text('Preparing · 0%'), findsOneWidget);

    await tester.pump(duration * 0.4);
    expect(ticked(tester), 1);
    expect(drawn.last, closeTo(0.4, 0.01));

    await tester.pump(duration * 0.3);
    expect(ticked(tester), 2);

    await tester.pump(duration * 0.3);
    expect(ticked(tester), 3);
    expect(drawn.last, 1);
  });

  testWidgets('with animations off it is done after the first frame', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(page(() => done++, reducedMotion: true));
    expect(done, 1);
    expect(find.text('Preparing · 100%'), findsOneWidget);
    expect(ticked(tester), 3);
    await tester.pump(duration);
    expect(done, 1);
  });
}
