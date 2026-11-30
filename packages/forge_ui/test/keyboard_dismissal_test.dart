import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';

void main() {
  late FocusNode first;
  late FocusNode second;
  late int pressed;

  setUp(() {
    first = FocusNode();
    second = FocusNode();
    pressed = 0;
  });

  tearDown(() {
    first.dispose();
    second.dispose();
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: ForgeTheme.light(),
      builder: (context, child) => KeyboardDismissal(child: child!),
      home: Scaffold(
        body: ListView(
          children: [
            TextField(focusNode: first),
            TextField(focusNode: second),
            ForgeButton(label: 'Press', onPressed: () => pressed++),
            const SizedBox(height: 200, child: Text('Elsewhere')),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    ),
  );

  Future<void> focusFirst(WidgetTester tester) async {
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    expect(first.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  }

  testWidgets('a drag of the scroll view closes the keyboard', (tester) async {
    await pump(tester);
    await focusFirst(tester);

    // From the field itself, so it is no tap outside.
    await tester.drag(find.byType(TextField).first, const Offset(0, -300));
    await tester.pump();

    expect(first.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a tap outside the field closes the keyboard', (tester) async {
    await pump(tester);
    await focusFirst(tester);

    await tester.tap(find.text('Elsewhere'));
    await tester.pump();

    expect(first.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('a tap on another field moves the focus and keeps the '
      'keyboard up', (tester) async {
    await pump(tester);
    await focusFirst(tester);

    await tester.tap(find.byType(TextField).last);
    await tester.pump();

    expect(first.hasFocus, isFalse);
    expect(second.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('a tap on a button still presses it', (tester) async {
    await pump(tester);
    await focusFirst(tester);

    await tester.tap(find.text('Press'));
    await tester.pump();

    expect(pressed, 1);
    expect(first.hasFocus, isFalse);
  });
}
