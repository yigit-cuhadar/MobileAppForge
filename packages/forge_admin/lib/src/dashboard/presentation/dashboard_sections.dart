import 'package:material_ui/material_ui.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';

import '../domain/dashboard.dart';
import 'dashboard_cubit.dart';
import 'dashboard_format.dart';

/// The width of a section's view toggle.
const _toggleWidth = 240.0;

/// Daily active and new users over the period, one chart each.
class GrowthSection extends StatelessWidget {
  const GrowthSection({super.key, required this.growth});

  final List<DayCount> growth;

  @override
  Widget build(BuildContext context) {
    return SectionCard.plain(
      title: 'Growth',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.md,
        children: [
          _LineOverTime(
            title: 'Daily active users',
            points: [
              for (final d in growth)
                if (d.active case final active?)
                  (day: d.day, value: active.toDouble()),
            ],
            format: countLabel,
          ),
          _LineOverTime(
            title: 'New users',
            points: [
              for (final d in growth)
                if (d.newUsers case final count?)
                  (day: d.day, value: count.toDouble()),
            ],
            format: countLabel,
          ),
        ],
      ),
    );
  }
}

/// A Forge line chart of dated values; a line needs two points.
class _LineOverTime extends StatelessWidget {
  const _LineOverTime({
    required this.title,
    required this.points,
    required this.format,
  });

  final String title;
  final List<({DateTime day, double value})> points;
  final String Function(double value) format;

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return Text('$title: too few days to draw.');
    return Chart.line(
      title: title,
      values: [for (final point in points) point.value],
      pointLabel: (i) =>
          '${format(points[i].value)} · ${shortDayLabel(points[i].day)}',
      startValue: format(points.first.value),
      endValue: format(points.last.value),
      startLabel: shortDayLabel(points.first.day),
      endLabel: shortDayLabel(points.last.day),
      semanticLabel:
          '$title from ${dayLabel(points.first.day)} '
          'to ${dayLabel(points.last.day)}',
    );
  }
}

/// The period's new users through the steps to paying.
class FunnelSection extends StatelessWidget {
  const FunnelSection({
    super.key,
    required this.steps,
    required this.funnel,
    required this.view,
    required this.onView,
  });

  /// The app's steps between installing and a trial.
  final List<FunnelStep> steps;
  final Funnel funnel;
  final FunnelView view;
  final ValueChanged<FunnelView> onView;

  @override
  Widget build(BuildContext context) {
    final f = funnel;
    final steps = [
      ('Installed', f.installed),
      for (final step in this.steps) (step.label, f.steps[step.field]),
      ('Trial started', f.trialStarted),
      ('Paid', f.paid),
    ];
    double? share(int? part, int? whole) =>
        part == null || whole == null || whole == 0 ? null : part / whole;
    return SectionCard.plain(
      title: 'Funnel',
      note: "The period's new users",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.md,
        children: [
          _Toggle(
            segments: const [
              ForgeSegment(value: FunnelView.bars, label: 'Bars'),
              ForgeSegment(value: FunnelView.table, label: 'Table'),
            ],
            selected: view,
            onChanged: onView,
          ),
          if (view == FunnelView.bars)
            for (final (label, users) in steps)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Gap.xs,
                children: [
                  FactRow(
                    label: label,
                    value:
                        '${countLabel(users)} · '
                        '${shareLabel(share(users, f.installed))} of installs',
                  ),
                  Progress.track(value: share(users, f.installed) ?? 0),
                ],
              )
          else
            _Table(
              columns: const [
                'Step',
                'Users',
                'Of installs',
                'From step before',
              ],
              rows: [
                for (final (i, (label, users)) in steps.indexed)
                  [
                    label,
                    countLabel(users),
                    shareLabel(share(users, f.installed)),
                    i == 0 ? '' : shareLabel(share(users, steps[i - 1].$2)),
                  ],
              ],
            ),
        ],
      ),
    );
  }
}

/// Day 1, 7 and 30 of the last weekly install cohorts.
class RetentionSection extends StatelessWidget {
  const RetentionSection({
    super.key,
    required this.cohorts,
    required this.view,
    required this.onView,
  });

  /// Null while never stored.
  final List<Cohort>? cohorts;
  final RetentionView view;
  final ValueChanged<RetentionView> onView;

  @override
  Widget build(BuildContext context) {
    final cohorts = this.cohorts;
    return SectionCard.plain(
      title: 'Retention',
      note: 'Weekly install cohorts',
      child: cohorts == null || cohorts.isEmpty
          ? const Text('No cohorts stored yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Gap.md,
              children: [
                _Toggle(
                  segments: const [
                    ForgeSegment(value: RetentionView.table, label: 'Table'),
                    ForgeSegment(value: RetentionView.curves, label: 'Curves'),
                  ],
                  selected: view,
                  onChanged: onView,
                ),
                if (view == RetentionView.table)
                  _Table(
                    columns: const [
                      'Install week',
                      'Users',
                      'Day 1',
                      'Day 7',
                      'Day 30',
                    ],
                    rows: [
                      for (final c in cohorts)
                        [
                          dayLabel(c.week),
                          countLabel(c.users),
                          for (final share in [c.d1, c.d7, c.d30])
                            share == null ? '' : shareLabel(share),
                        ],
                    ],
                  )
                else
                  _RetentionCurves(cohorts: cohorts),
              ],
            ),
    );
  }
}

/// Day 1, 7 and 30 retention by install week on one percent scale; a
/// cohort counts on a day once that day is complete.
class _RetentionCurves extends StatelessWidget {
  const _RetentionCurves({required this.cohorts});

  final List<Cohort> cohorts;

  @override
  Widget build(BuildContext context) {
    final first = cohorts.first.week;
    final last = cohorts.last.week;
    return MultiSeriesChart.shared(
      title: 'Retention curves',
      series: [
        for (final (label, look, share) in [
          ('Day 1', SeriesLook.accent, (Cohort c) => c.d1),
          ('Day 7', SeriesLook.info, (Cohort c) => c.d7),
          ('Day 30', SeriesLook.success, (Cohort c) => c.d30),
        ])
          ChartSeries(
            label: label,
            points: [
              for (final c in cohorts)
                if (share(c) case final value?) (day: c.week, value: value),
            ],
            format: shareLabel,
            look: look,
          ),
      ],
      gridlines: [
        for (final value in [0.0, 0.25, 0.5])
          (value: value, label: shareLabel(value)),
      ],
      from: first,
      to: last,
      dateLabel: dayLabel,
      startLabel: shortDayLabel(first),
      endLabel: shortDayLabel(last),
      semanticLabel:
          'Day 1, 7 and 30 retention by install week from '
          '${dayLabel(first)} to ${dayLabel(last)}',
    );
  }
}

/// RevenueCat's overview, the same whatever the period.
class RevenueSection extends StatelessWidget {
  const RevenueSection({super.key, required this.revenue, required this.env});

  /// Null while never stored.
  final RevenueSnapshot? revenue;
  final AppEnv env;

  @override
  Widget build(BuildContext context) {
    final r = revenue;
    return SectionCard.plain(
      title: 'Revenue',
      child: !env.isProd
          ? const Text(
              'RevenueCat has one project, so revenue is shown on the '
              'production panel only.',
            )
          : r == null
          ? const Text('No revenue snapshot stored yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Gap.sm,
              children: [
                FactRow(label: 'MRR', value: moneyLabel(r.mrr, r.currency)),
                FactRow(
                  label: 'Revenue 28 days',
                  value: moneyLabel(r.revenue28d, r.currency),
                ),
                FactRow(
                  label: 'Active subscriptions',
                  value: countLabel(r.activeSubscriptions),
                ),
                FactRow(
                  label: 'Active trials',
                  value: countLabel(r.activeTrials),
                ),
              ],
            ),
    );
  }
}

/// The latest refunds and billing issues, newest first, each opening its
/// user's page through [onUser].
class BillingSection extends StatelessWidget {
  const BillingSection({
    super.key,
    required this.events,
    required this.failure,
    required this.onUser,
  });

  /// Null until loaded.
  final List<BillingEvent>? events;
  final Failure? failure;
  final ValueChanged<String> onUser;

  @override
  Widget build(BuildContext context) {
    final events = this.events;
    final failure = this.failure;
    return SectionCard.plain(
      title: 'Refunds and billing issues',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          if (failure != null)
            Text("Couldn't load: ${dashboardFailureText(failure)}")
          else if (events == null)
            const LoadingView(),
          if (events != null && events.isEmpty)
            const Text('None so far.')
          else
            for (final event in events ?? const <BillingEvent>[])
              Row(
                spacing: Gap.md,
                children: [
                  Expanded(
                    child: Text(
                      [
                        timeLabel(event.at),
                        billingKindLabel(event.kind),
                        event.productId ?? unknownLabel,
                      ].join(' · '),
                    ),
                  ),
                  if (event.uid case final uid?)
                    ForgeButton(
                      label: uid,
                      variant: ForgeButtonVariant.text,
                      size: ForgeButtonSize.small,
                      onPressed: () => onUser(uid),
                    )
                  else
                    const Text('Deleted account'),
                ],
              ),
        ],
      ),
    );
  }
}

/// The paywall A/B test's arms in the period, one row each.
class PaywallTestSection extends StatelessWidget {
  const PaywallTestSection({
    super.key,
    required this.setup,
    required this.arms,
  });

  final PaywallTestSetup setup;
  final List<PaywallArm> arms;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SectionCard.plain(
      title: 'Paywall test',
      note: 'Remote Config ${setup.key} · this period',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          _Table(
            columns: [
              'Layout',
              'Views',
              'Purchases',
              'Conversion',
              ...setup.plans.values,
            ],
            rows: [
              for (final arm in arms)
                [
                  setup.arms[arm.arm] ?? arm.arm,
                  countLabel(arm.views),
                  countLabel(arm.purchases),
                  shareLabel(arm.conversion),
                  // A plan's share of the arm's purchases.
                  for (final plan in setup.plans.keys)
                    shareLabel(switch ((arm.plans[plan], arm.purchases)) {
                      (final part?, final whole?) when whole > 0 =>
                        part / whole,
                      _ => null,
                    }),
                ],
            ],
          ),
          Text(
            'Users who turned off Share usage data are not counted. The '
            'winner is read in Firebase A/B Testing.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// One of the app's sections ([DashboardMetrics.sections]).
class FactsSection extends StatelessWidget {
  const FactsSection(this.section, {super.key});

  final FactSection section;

  @override
  Widget build(BuildContext context) {
    return SectionCard.plain(
      title: section.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          for (final (label, value) in section.facts)
            FactRow(label: label, value: value),
        ],
      ),
    );
  }
}

class QualitySection extends StatelessWidget {
  const QualitySection({super.key, required this.quality});

  final Quality quality;

  @override
  Widget build(BuildContext context) {
    final q = quality;
    final issues = q.topIssues;
    return SectionCard.plain(
      title: 'Quality',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gap.sm,
        children: [
          FactRow(
            label: 'Crash-free users',
            value: shareLabel(q.crashFreeUsers),
          ),
          FactRow(label: 'Handled errors', value: countLabel(q.handledErrors)),
          FactRow(
            label: 'Top issues',
            value: switch (issues) {
              null => unknownLabel,
              [] => 'None',
              _ => '',
            },
          ),
          for (final issue in issues ?? const <Issue>[])
            Text('${issue.title} · ${countLabel(issue.users)} users'),
        ],
      ),
    );
  }
}

/// A label and its figure on one line.
class FactRow extends StatelessWidget {
  const FactRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Gap.md,
      children: [
        Expanded(child: Text(label)),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: ForgeStyle.of(context).data,
          ),
        ),
      ],
    );
  }
}

class _Toggle<T> extends StatelessWidget {
  const _Toggle({
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<ForgeSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _toggleWidth),
      child: ForgeSegmentedControl<T>(
        segments: segments,
        selected: selected,
        onChanged: onChanged,
      ),
    ),
  );
}

/// Text cells under their column names; scrolls sideways when narrow.
class _Table extends StatelessWidget {
  const _Table({required this.columns, required this.rows});

  final List<String> columns;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: [
          for (final (i, name) in columns.indexed)
            DataColumn(label: Text(name), numeric: i > 0),
        ],
        rows: [
          for (final row in rows)
            DataRow(cells: [for (final cell in row) DataCell(Text(cell))]),
        ],
      ),
    );
  }
}
