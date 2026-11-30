import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge_admin/src/dashboard/domain/dashboard.dart';
import 'package:forge_admin/src/dashboard/presentation/dashboard_cubit.dart';
import 'package:forge_admin/src/dashboard/presentation/dashboard_sections.dart';
import 'package:forge_ui/forge_ui.dart';

Future<void> _show(WidgetTester tester, Widget section) => tester.pumpWidget(
  MaterialApp(
    theme: ForgeTheme.light(),
    home: Scaffold(body: SingleChildScrollView(child: section)),
  ),
);

void main() {
  testWidgets("the funnel lists the app's steps between install and trial", (
    tester,
  ) async {
    final views = <FunnelView>[];
    await _show(
      tester,
      FunnelSection(
        steps: const [FunnelStep('onboardingComplete', 'Onboarding complete')],
        funnel: const Funnel(
          installed: 20,
          steps: {'onboardingComplete': 15},
          trialStarted: 3,
          paid: 1,
        ),
        view: FunnelView.bars,
        onView: views.add,
      ),
    );

    expect(
      [
        for (final row in tester.widgetList<FactRow>(find.byType(FactRow)))
          (row.label, row.value),
      ],
      [
        ('Installed', '20 · 100% of installs'),
        ('Onboarding complete', '15 · 75% of installs'),
        ('Trial started', '3 · 15% of installs'),
        ('Paid', '1 · 5% of installs'),
      ],
    );
    await tester.tap(find.text('Table'));
    expect(views, [FunnelView.table]);
  });

  testWidgets("an app's section shows its facts in order", (tester) async {
    await _show(
      tester,
      const FactsSection(
        FactSection('Usage', [
          ('Program starts', '6'),
          ('Top program', 'None'),
        ]),
      ),
    );

    expect(find.text('Usage'), findsOneWidget);
    expect(
      [
        for (final row in tester.widgetList<FactRow>(find.byType(FactRow)))
          (row.label, row.value),
      ],
      [('Program starts', '6'), ('Top program', 'None')],
    );
  });
}
