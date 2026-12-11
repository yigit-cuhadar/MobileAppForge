import 'domain/dashboard.dart';

/// What the Dashboard needs of the app: where forge_functions'
/// `dashboard` stores its reports and deploys its callables, and the
/// app's part of the reports, as the functions' config has them.
class DashboardSetup {
  const DashboardSetup({
    required this.functionsRegion,
    required this.collection,
    required this.rangeFunction,
    required this.refreshFunction,
    required this.funnel,
    required this.metrics,
    this.paywallTest,
    this.billingFunction,
  });

  /// Where the callables are deployed.
  final String functionsRegion;

  /// The collection of the stored reports, which only admins may read.
  final String collection;

  /// Reports a custom range live.
  final String rangeFunction;

  /// Runs the nightly refresh now.
  final String refreshFunction;

  /// The funnel's steps between installing and a trial, in order.
  final List<FunnelStep> funnel;
  final DashboardMetrics metrics;

  /// The paywall A/B test the functions count, if any.
  final PaywallTestSetup? paywallTest;

  /// Lists the latest refunds and billing issues; null in an app without
  /// RevenueCat, whose page shows none.
  final String? billingFunction;

  /// Every tile, in page order, as `buildReport` orders them.
  List<DashboardTile> get tiles => [
    DashboardTile.dailyActiveUsers,
    DashboardTile.monthlyActiveUsers,
    DashboardTile.newUsers,
    for (final step in funnel) ?step.tile,
    ...metrics.tiles,
    DashboardTile.trialStarts,
    DashboardTile.paidConversion,
    DashboardTile.mrr,
    DashboardTile.crashFreeUsers,
  ];
}
