import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(WidgetTester tester, List<TrialStep> steps) =>
      tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.light(),
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 360, child: TrialTimeline(steps: steps)),
            ),
          ),
        ),
      );

  const first = TrialStep(icon: ForgeIcons.lock, title: 'A', detail: 'a');
  const middle = TrialStep(icon: ForgeIcons.star, title: 'B', detail: 'b');
  const last = TrialStep(icon: ForgeIcons.check, title: 'C', detail: 'c');

  testWidgets('one strip: the first step at the start, the last at the end', (
    tester,
  ) async {
    await pump(tester, const [first, last]);

    final a = tester.getRect(find.text('A'));
    final c = tester.getRect(find.text('C'));
    expect(a.top, c.top);
    expect(a.left, lessThan(80));
    expect(c.right, greaterThan(300));
    expect(tester.getRect(find.text('a')).top, greaterThan(a.bottom - 1));
    expect(find.byType(ForgeIcon), findsNWidgets(2));
  });

  testWidgets('a step between is a dot that screen readers read in order', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const [first, middle, last]);

    expect(find.text('B'), findsNothing);
    expect(find.byType(ForgeIcon), findsNWidgets(3));
    final xs = [
      for (final label in ['A\na', 'B\nb', 'C\nc'])
        tester.getCenter(find.bySemanticsLabel(label)).dx,
    ];
    expect(xs, orderedEquals([...xs]..sort()));
    semantics.dispose();
  });
}
