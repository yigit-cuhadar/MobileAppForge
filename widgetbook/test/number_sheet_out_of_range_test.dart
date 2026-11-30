import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:forge_widgetbook/use_cases/number_sheet.dart';

void main() {
  testWidgets('the out-of-range use case shows the error under the field', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(body: Builder(builder: numberSheetOutOfRange)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Enter 1–300'), findsOneWidget);
  });
}
