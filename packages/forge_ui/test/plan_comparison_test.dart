import 'package:flutter_test/flutter_test.dart';
import 'package:forge_ui/forge_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('each row reads as its label and both plans', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: ForgeTheme.light(),
        home: const Scaffold(
          body: PlanComparison(
            first: 'Free',
            second: 'Premium',
            features: [
              (label: '[FEATURE ONE]', first: true, second: true),
              (label: '[FEATURE TWO]', first: false, second: true),
            ],
            yesLabel: 'yes',
            noLabel: 'no',
          ),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel('[FEATURE ONE]: Free yes, Premium yes'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('[FEATURE TWO]: Free no, Premium yes'),
      findsOneWidget,
    );
    expect(find.byType(ForgeIcon), findsNWidgets(3));
    semantics.dispose();
  });
}
