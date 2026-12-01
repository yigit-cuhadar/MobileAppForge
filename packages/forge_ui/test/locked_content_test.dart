import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  var childTaps = 0;
  var actions = 0;

  Future<void> pump(
    WidgetTester tester, {
    required bool locked,
    String? detail,
  }) {
    childTaps = 0;
    actions = 0;
    return tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: Center(
            child: LockedContent(
              locked: locked,
              title: 'Locked',
              detail: detail,
              actionLabel: 'Unlock',
              onAction: () => actions++,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => childTaps++,
                child: const ColoredBox(
                  key: Key('child'),
                  color: Color(0xFF888888),
                  child: SizedBox(width: 300, height: 40),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('unlocked passes the child through', (tester) async {
    await pump(tester, locked: false);
    expect(find.byType(ImageFiltered), findsNothing);
    expect(find.text('Locked'), findsNothing);
    await tester.tap(find.byKey(const Key('child')));
    expect(childTaps, 1);
    expect(actions, 0);
  });

  testWidgets('locked blocks the child and a tap on the area acts', (
    tester,
  ) async {
    await pump(tester, locked: true);
    expect(find.byType(ImageFiltered), findsOneWidget);
    await tester.tapAt(
      tester.getTopLeft(find.byKey(const Key('child'))) + const Offset(5, 5),
    );
    expect(childTaps, 0);
    expect(actions, 1);
  });

  testWidgets('the button acts once', (tester) async {
    await pump(tester, locked: true, detail: 'More');
    expect(find.text('More'), findsOneWidget);
    await tester.tap(find.text('Unlock'));
    expect(actions, 1);
  });

  testWidgets('the overlay sets the minimum height', (tester) async {
    await pump(tester, locked: true, detail: 'More');
    expect(tester.getSize(find.byType(LockedContent)).height, greaterThan(40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('is one button labelled with title and detail', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, locked: true, detail: 'More');
    expect(
      tester.getSemantics(find.byType(LockedContent)),
      matchesSemantics(
        label: 'Locked. More',
        isButton: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });
}
