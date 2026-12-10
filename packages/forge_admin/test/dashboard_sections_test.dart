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

  testWidgets('the paywall test has a row per arm, plans as shares', (
    tester,
  ) async {
    await _show(
      tester,
      const PaywallTestSection(
        setup: PaywallTestSetup(
          key: 'paywall_layout',
          arms: {'a': 'A · List', 'b': 'B · Cards'},
          plans: {'yearly': 'Yearly', 'monthly': 'Monthly'},
        ),
        arms: [
          PaywallArm(
            arm: 'a',
            views: 50,
            purchases: 5,
            conversion: 0.1,
            plans: {'yearly': 4, 'monthly': 1},
          ),
          PaywallArm(arm: 'b', views: 0, purchases: 0, plans: {'yearly': 0}),
        ],
      ),
    );

    expect(find.text('Paywall test'), findsOneWidget);
    expect(
      find.text('Remote Config paywall_layout · this period'),
      findsOneWidget,
    );
    final table = tester.widget<DataTable>(find.byType(DataTable));
    String cell(DataCell cell) => (cell.child as Text).data!;
    expect(
      [for (final column in table.columns) (column.label as Text).data],
      ['Layout', 'Views', 'Purchases', 'Conversion', 'Yearly', 'Monthly'],
    );
    expect(
      [
        for (final row in table.rows) [for (final c in row.cells) cell(c)],
      ],
      [
        ['A · List', '50', '5', '10%', '80%', '20%'],
        ['B · Cards', '0', '0', '—', '—', '—'],
      ],
    );
    expect(find.textContaining('Share usage data'), findsOneWidget);
  });

  testWidgets('billing events open their user; a deleted one cannot', (
    tester,
  ) async {
    final opened = <String>[];
    await _show(
      tester,
      BillingSection(
        events: [
          BillingEvent(
            at: DateTime(2026, 11, 20, 9, 30),
            uid: 'u1',
            productId: 'yearly',
            kind: BillingKind.refund,
          ),
          BillingEvent(
            at: DateTime(2026, 11, 19, 8),
            uid: null,
            productId: null,
            kind: BillingKind.billingIssue,
          ),
        ],
        failure: null,
        onUser: opened.add,
      ),
    );

    expect(find.text('2026-11-20 09:30 · Refund · yearly'), findsOneWidget);
    expect(find.text('2026-11-19 08:00 · Billing issue · —'), findsOneWidget);
    expect(find.text('Deleted account'), findsOneWidget);
    await tester.tap(find.text('u1'));
    expect(opened, ['u1']);
  });

  testWidgets('no billing events says so', (tester) async {
    await _show(
      tester,
      BillingSection(events: const [], failure: null, onUser: (_) {}),
    );
    expect(find.text('None so far.'), findsOneWidget);
  });
}
