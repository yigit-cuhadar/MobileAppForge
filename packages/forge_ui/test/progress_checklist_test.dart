import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  const duration = Duration(seconds: 3);

  Widget page(VoidCallback onDone, {bool reducedMotion = false}) => MaterialApp(
    theme: ForgeTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reducedMotion),
      child: Scaffold(
        body: ProgressChecklist(
          title: 'Preparing',
          items: const ['One', 'Two', 'Three'],
          duration: duration,
          onDone: onDone,
        ),
      ),
    ),
  );

  testWidgets('calls onDone once, when the duration is over', (tester) async {
    var done = 0;
    await tester.pumpWidget(page(() => done++));
    await tester.pump(duration - const Duration(milliseconds: 100));
    expect(done, 0);

    await tester.pump(const Duration(milliseconds: 200));
    expect(done, 1);
    expect(find.text('100%'), findsOneWidget);

    await tester.pumpWidget(page(() => done++));
    await tester.pump(duration);
    expect(done, 1);
  });

  testWidgets('with animations off it is done after the first frame', (
    tester,
  ) async {
    var done = 0;
    await tester.pumpWidget(page(() => done++, reducedMotion: true));
    expect(done, 1);
    expect(find.text('100%'), findsOneWidget);
    await tester.pump(duration);
    expect(done, 1);
  });
}
