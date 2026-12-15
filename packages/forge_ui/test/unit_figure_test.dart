import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the unit follows the value in ink-muted', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(body: UnitFigure('82.4', unit: '[UNIT]')),
      ),
    );

    final text = tester.widget<Text>(find.byType(Text));
    expect(text.textSpan!.toPlainText(), '82.4 [UNIT]');
    final unit = (text.textSpan! as TextSpan).children!.single as TextSpan;
    expect(
      unit.style!.color,
      ForgeTheme.light().extension<ForgeStyle>()!.colors.inkMuted,
    );
  });
}
