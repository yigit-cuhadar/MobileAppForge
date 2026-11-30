import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  ({double? value})? result;
  var closed = false;

  Future<void> open(
    WidgetTester tester, {
    double? value,
    NumberBounds bounds = const NumberBounds(1, 300, decimals: 1),
  }) async {
    result = null;
    closed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showNumberSheet(
                  context,
                  title: 'Weight',
                  label: 'Value',
                  unit: 'kg',
                  bounds: bounds,
                  error: 'Out of range',
                  value: value,
                  clearLabel: 'Clear',
                  saveLabel: 'Save',
                );
                closed = true;
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('saves a typed value within the bounds', (tester) async {
    await open(tester, value: 80);
    expect(find.text('80'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '82,5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((closed, result?.value), (true, 82.5));
  });

  testWidgets('a value outside the bounds keeps it open with the error', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Clear'), findsNothing);
    await tester.enterText(find.byType(TextField), '400');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Out of range'), findsOneWidget);
    expect(closed, isFalse);

    await tester.enterText(find.byType(TextField), '40');
    await tester.pump();
    expect(find.text('Out of range'), findsNothing);
  });

  testWidgets('a whole-number sheet takes no decimal point', (tester) async {
    await open(tester, bounds: const NumberBounds(1, 100));
    await tester.enterText(find.byType(TextField), '2.5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((closed, result?.value), (true, 25));
  });

  testWidgets('Clear and an empty Save clear the value', (tester) async {
    await open(tester, value: 80);
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNotNull);
    expect(result!.value, isNull);

    await open(tester, value: 80);
    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result!.value, isNull);
  });
}
