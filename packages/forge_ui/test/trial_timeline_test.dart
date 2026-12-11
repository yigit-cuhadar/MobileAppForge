import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('steps run in one row: first at the start, last at the end', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 360,
              child: TrialTimeline(
                steps: [
                  TrialStep(icon: ForgeIcons.lock, title: 'A', detail: 'a'),
                  TrialStep(icon: ForgeIcons.star, title: 'B', detail: 'b'),
                  TrialStep(icon: ForgeIcons.check, title: 'C', detail: 'c'),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final a = tester.getRect(find.text('A'));
    final b = tester.getRect(find.text('B'));
    final c = tester.getRect(find.text('C'));
    expect(a.top, b.top);
    expect(b.top, c.top);
    expect(a.left, 0);
    expect(b.center.dx, closeTo(180, 1));
    expect(c.right, 360);
    expect(find.byType(ForgeIcon), findsNWidgets(3));
  });
}
