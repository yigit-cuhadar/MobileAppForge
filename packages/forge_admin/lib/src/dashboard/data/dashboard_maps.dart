import '../dashboard_setup.dart';
import '../domain/dashboard.dart';

/// Reads the dashboard documents and the callables' answers as the
/// functions write them (forge_functions' `dashboard`), a report with
/// [_setup]'s tiles, funnel and metrics. Every field is read defensively:
/// one missing or of another type is null, never an error.
class DashboardMaps {
  const DashboardMaps(this._setup);

  final DashboardSetup _setup;

  Report report(Map<Object?, Object?> data) {
    final tiles = _map(data['tiles']);
    final funnel = _map(data['funnel']);
    final quality = _map(data['quality']);
    final plans = _setup.paywallTest?.plans.keys ?? const <String>[];
    final from = day(data['from']);
    final to = day(data['to']);
    return Report(
      range: from == null || to == null ? null : DayRange(from, to),
      tiles: {
        for (final tile in _setup.tiles)
          tile: TileValue(
            value: _double(_map(tiles[tile.name])['value']),
            previous: _double(_map(tiles[tile.name])['previous']),
          ),
      },
      growth: [
        for (final row in _list(data['growth']).map(_map))
          if (day(row['day']) case final day?)
            DayCount(
              day: day,
              active: _int(row['active']),
              newUsers: _int(row['new']),
            ),
      ],
      funnel: Funnel(
        installed: _int(funnel['installed']),
        steps: {
          for (final step in _setup.funnel)
            step.field: _int(funnel[step.field]),
        },
        trialStarted: _int(funnel['trialStarted']),
        paid: _int(funnel['paid']),
      ),
      appSections: _setup.metrics.sections(data),
      paywallArms: [
        for (final row in _list(_map(data['paywallTest'])['arms']).map(_map))
          if (_string(row['arm']) case final arm?)
            PaywallArm(
              arm: arm,
              views: _int(row['views']),
              purchases: _int(row['purchases']),
              conversion: _double(row['conversion']),
              plans: {
                for (final plan in plans) plan: _int(_map(row['plans'])[plan]),
              },
            ),
      ],
      quality: Quality(
        crashFreeUsers: _double(quality['crashFreeUsers']),
        handledErrors: _int(quality['handledErrors']),
        topIssues: quality['topIssues'] is List
            ? [
                for (final issue in _list(quality['topIssues']).map(_map))
                  Issue(
                    title: _string(issue['title']) ?? '',
                    users: _int(issue['users']),
                  ),
              ]
            : null,
      ),
    );
  }

  static List<Cohort> retention(Map<Object?, Object?> data) => [
    for (final row in _list(data['cohorts']).map(_map))
      if (day(row['week']) case final week?)
        Cohort(
          week: week,
          users: _int(row['users']),
          d1: _double(row['d1']),
          d7: _double(row['d7']),
          d30: _double(row['d30']),
        ),
  ];

  static RevenueSnapshot revenue(Map<Object?, Object?> data) => RevenueSnapshot(
    mrr: _double(data['mrr']),
    revenue28d: _double(data['revenue28d']),
    activeSubscriptions: _int(data['activeSubscriptions']),
    activeTrials: _int(data['activeTrials']),
    currency: _string(data['currency']),
  );

  /// A `dashboardBilling` answer's `events`, newest first as given.
  static List<BillingEvent> billing(Map<Object?, Object?> data) => [
    for (final row in _list(data['events']).map(_map))
      if (row['atMillis'] case final num millis)
        BillingEvent(
          at: DateTime.fromMillisecondsSinceEpoch(millis.toInt()),
          uid: _string(row['uid']),
          productId: _string(row['productId']),
          kind: switch (row['kind']) {
            'refund' => BillingKind.refund,
            'billing-issue' => BillingKind.billingIssue,
            _ => BillingKind.unknown,
          },
        ),
  ];

  static DashboardStatus status(Map<Object?, Object?> data) => DashboardStatus(
    state: switch (data['state']) {
      'ok' => RefreshState.ok,
      'no-data' => RefreshState.noData,
      'error' => RefreshState.error,
      _ => RefreshState.unknown,
    },
    lastDay: day(data['lastDay']),
    updatedAt: switch (data['updatedAtMillis']) {
      final num millis => DateTime.fromMillisecondsSinceEpoch(millis.toInt()),
      _ => null,
    },
    message: _string(data['message']),
  );

  static final _day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  /// A real calendar day as `YYYY-MM-DD`, at UTC midnight; else null.
  static DateTime? day(Object? value) {
    if (value is! String) return null;
    final match = _day.firstMatch(value);
    if (match == null) return null;
    final [year, month, dayOfMonth] = [
      for (var i = 1; i <= 3; i++) int.parse(match.group(i)!),
    ];
    final parsed = DateTime.utc(year, month, dayOfMonth);
    return parsed.month == month && parsed.day == dayOfMonth ? parsed : null;
  }

  /// [value] as `YYYY-MM-DD`.
  static String dayString(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  static Map<Object?, Object?> _map(Object? value) =>
      value is Map ? value : const {};

  static List<Object?> _list(Object? value) => value is List ? value : const [];

  static double? _double(Object? value) =>
      value is num && value.isFinite ? value.toDouble() : null;

  static int? _int(Object? value) =>
      value is num && value.isFinite ? value.round() : null;

  static String? _string(Object? value) => value is String ? value : null;
}
