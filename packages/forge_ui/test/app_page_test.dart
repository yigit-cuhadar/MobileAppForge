import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<String> asked;

  Future<void> pump(WidgetTester tester, {required bool canPop}) async {
    asked = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light().copyWith(platform: TargetPlatform.iOS),
        home: Navigator(
          pages: [
            const AppPage(key: ValueKey('home'), child: Text('home')),
            AppPage(
              key: const ValueKey('edit'),
              child: PopScope(
                canPop: canPop,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) asked.add('asked');
                },
                child: const Scaffold(body: Center(child: Text('edit'))),
              ),
            ),
          ],
          onDidRemovePage: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipe(WidgetTester tester, double dx) async {
    final gesture = await tester.startGesture(const Offset(5, 300));
    await gesture.moveBy(const Offset(20, 0));
    await gesture.moveBy(Offset(dx, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('a page that refuses to pop springs back from the edge swipe '
      'and asks', (tester) async {
    await pump(tester, canPop: false);
    await swipe(tester, 600);
    expect(asked, ['asked']);
    expect(find.text('edit'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(Scaffold)).dx, 0);
  });

  testWidgets('a short swipe springs back without asking', (tester) async {
    await pump(tester, canPop: false);
    await swipe(tester, 40);
    expect(asked, isEmpty);
    expect(find.text('edit'), findsOneWidget);
  });
}
