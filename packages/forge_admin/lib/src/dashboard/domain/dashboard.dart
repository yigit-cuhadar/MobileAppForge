import 'package:forge_core/forge_core.dart';

/// The stored periods, `dashboard/p<days>`, each ending at the latest day
/// with Analytics data.
enum DashboardPreset {
  days7(7),
  days30(30),
  days90(90);

  const DashboardPreset(this.days);
  final int days;
}

/// An inclusive range of days; each end is a UTC midnight.
class DayRange extends Equatable {
  const DayRange(this.from, this.to);

  final DateTime from;
  final DateTime to;

  /// The number of days, both ends included.
  int get days => to.difference(from).inDays + 1;

  @override
  List<Object?> get props => [from, to];
}

/// How a tile's figure reads: a count, a share of users (compared in
/// points) or money.
enum TileKind { count, share, money }

/// A figure on top of the page; [name] is its key in a report's `tiles`.
/// For every tile higher is better. Tiles are constants, equal only to
/// themselves.
class DashboardTile {
  const DashboardTile(this.name, this.label, {this.kind = TileKind.count});

  /// A share of the period's installs; how a funnel step's tile reads.
  const DashboardTile.share(this.name, this.label) : kind = TileKind.share;

  final String name;
  final String label;
  final TileKind kind;

  // Every report's own tiles (forge_functions' `buildReport`).
  static const dailyActiveUsers = DashboardTile(
    'dailyActiveUsers',
    'Daily active users',
  );
  static const monthlyActiveUsers = DashboardTile(
    'monthlyActiveUsers',
    'Monthly active users',
  );
  static const newUsers = DashboardTile('newUsers', 'New users');
  static const trialStarts = DashboardTile('trialStarts', 'Trial starts');
  static const paidConversion = DashboardTile.share(
    'paidConversion',
    'Paid conversion',
  );
  static const mrr = DashboardTile('mrr', 'MRR', kind: TileKind.money);
  static const crashFreeUsers = DashboardTile.share(
    'crashFreeUsers',
    'Crash-free users',
  );
}

/// A step of the install funnel between installing and a trial, as the
/// functions' `funnel` config names it: [field] is its count in a
/// report's `funnel`; with a [tile], the share of installs that reached
/// it is a tile too.
class FunnelStep {
  const FunnelStep(this.field, this.label, {this.tile});

  final String field;
  final String label;
  final DashboardTile? tile;
}

/// A figure of the period and of the equally long period before it; either
/// is null when unknown. Shares are from 0 to 1.
class TileValue extends Equatable {
  const TileValue({this.value, this.previous});

  final double? value;
  final double? previous;

  @override
  List<Object?> get props => [value, previous];
}

/// Active and new users of one day.
class DayCount extends Equatable {
  const DayCount({required this.day, this.active, this.newUsers});

  final DateTime day;
  final int? active;
  final int? newUsers;

  @override
  List<Object?> get props => [day, active, newUsers];
}

/// The period's new users, and how many of them reached each step: the
/// app's [steps] by [FunnelStep.field], then a trial and paying.
class Funnel extends Equatable {
  const Funnel({
    this.installed,
    this.steps = const {},
    this.trialStarted,
    this.paid,
  });

  final int? installed;
  final Map<String, int?> steps;
  final int? trialStarted;
  final int? paid;

  @override
  List<Object?> get props => [installed, steps, trialStarted, paid];
}

/// A paywall A/B test as forge_functions' `paywallTest` config counts it:
/// the Remote Config [key] that picks the arm, each arm's label by its
/// code, and each counted plan's label by its code, in table order.
class PaywallTestSetup {
  const PaywallTestSetup({
    required this.key,
    required this.arms,
    required this.plans,
  });

  final String key;
  final Map<String, String> arms;
  final Map<String, String> plans;
}

/// An arm of the paywall test in a period: paywall views, purchases (and
/// those of each plan, by plan code) and purchases per view.
class PaywallArm extends Equatable {
  const PaywallArm({
    required this.arm,
    this.views,
    this.purchases,
    this.conversion,
    this.plans = const {},
  });

  final String arm;
  final int? views;
  final int? purchases;

  /// From 0 to 1; null without views.
  final double? conversion;
  final Map<String, int?> plans;

  @override
  List<Object?> get props => [arm, views, purchases, conversion, plans];
}

/// A section of labelled figures.
class FactSection extends Equatable {
  const FactSection(this.title, this.facts);

  final String title;
  final List<(String label, String value)> facts;

  @override
  List<Object?> get props => [title, facts];
}

/// The app's own metrics, as forge_functions' `ReportMetrics` adds them
/// to every report.
abstract interface class DashboardMetrics {
  /// The app's tiles, placed after the funnel's.
  List<DashboardTile> get tiles;

  /// The app's sections of [report] (a report as the functions write it),
  /// shown after Revenue. Read every field defensively: one missing or of
  /// another type is unknown, never an error.
  List<FactSection> sections(Map<Object?, Object?> report);
}

/// A Crashlytics issue and how many installations it reached.
class Issue extends Equatable {
  const Issue({required this.title, this.users});

  final String title;
  final int? users;

  @override
  List<Object?> get props => [title, users];
}

/// Crashlytics in the period; all null when there is no Crashlytics data.
class Quality extends Equatable {
  const Quality({this.crashFreeUsers, this.handledErrors, this.topIssues});

  final double? crashFreeUsers;
  final int? handledErrors;
  final List<Issue>? topIssues;

  @override
  List<Object?> get props => [crashFreeUsers, handledErrors, topIssues];
}

/// Every metric of a period (forge_functions' `dashboard/report.ts`).
class Report extends Equatable {
  const Report({
    required this.range,
    required this.tiles,
    required this.growth,
    required this.funnel,
    required this.appSections,
    this.paywallArms = const [],
    required this.quality,
  });

  /// Null when the report did not say.
  final DayRange? range;

  /// Every tile of the setup, in page order.
  final Map<DashboardTile, TileValue> tiles;

  /// One entry per day, in order.
  final List<DayCount> growth;
  final Funnel funnel;

  /// [DashboardMetrics.sections].
  final List<FactSection> appSections;

  /// The paywall test's arms; none in a report from before the test was
  /// counted.
  final List<PaywallArm> paywallArms;
  final Quality quality;

  @override
  List<Object?> get props => [
    range,
    tiles,
    growth,
    funnel,
    appSections,
    paywallArms,
    quality,
  ];
}

/// A weekly install cohort; a day-N share (0 to 1) is null until known.
class Cohort extends Equatable {
  const Cohort({required this.week, this.users, this.d1, this.d7, this.d30});

  /// The week's Monday.
  final DateTime week;
  final int? users;
  final double? d1;
  final double? d7;
  final double? d30;

  @override
  List<Object?> get props => [week, users, d1, d7, d30];
}

/// RevenueCat's overview metrics, independent of the period; money in
/// [currency].
class RevenueSnapshot extends Equatable {
  const RevenueSnapshot({
    this.mrr,
    this.revenue28d,
    this.activeSubscriptions,
    this.activeTrials,
    this.currency,
  });

  final double? mrr;
  final double? revenue28d;
  final int? activeSubscriptions;
  final int? activeTrials;

  /// An ISO 4217 code; null when the snapshot did not say.
  final String? currency;

  @override
  List<Object?> get props => [
    mrr,
    revenue28d,
    activeSubscriptions,
    activeTrials,
    currency,
  ];
}

/// What went wrong with a payment: a refund, or a charge that failed
/// ([unknown] for a kind this panel does not know).
enum BillingKind { refund, billingIssue, unknown }

/// A refund or a failed charge RevenueCat reported.
class BillingEvent extends Equatable {
  const BillingEvent({
    required this.at,
    required this.uid,
    required this.productId,
    required this.kind,
  });

  final DateTime at;

  /// Null once the account is deleted.
  final String? uid;
  final String? productId;
  final BillingKind kind;

  @override
  List<Object?> get props => [at, uid, productId, kind];
}

/// How the last refresh went; [unknown] for a state this panel does not
/// know.
enum RefreshState { ok, noData, error, unknown }

/// `dashboard/status`.
class DashboardStatus extends Equatable {
  const DashboardStatus({
    required this.state,
    this.lastDay,
    this.updatedAt,
    this.message,
  });

  final RefreshState state;

  /// The latest day with Analytics data; null before the first export.
  final DateTime? lastDay;
  final DateTime? updatedAt;

  /// The parts that failed, when any did.
  final String? message;

  @override
  List<Object?> get props => [state, lastDay, updatedAt, message];
}

/// Everything the nightly refresh stores; a part is null while it has
/// never been stored.
class DashboardData extends Equatable {
  const DashboardData({
    this.status,
    this.reports = const {},
    this.retention,
    this.revenue,
  });

  final DashboardStatus? status;
  final Map<DashboardPreset, Report> reports;
  final List<Cohort>? retention;
  final RevenueSnapshot? revenue;

  /// Nothing to show before the first Analytics export.
  bool get hasNoData =>
      reports.isEmpty &&
      (status == null || status!.state == RefreshState.noData);

  @override
  List<Object?> get props => [status, reports, retention, revenue];
}

/// No Analytics export has landed yet, so no range can be reported.
final class DashboardNoDataFailure extends Failure {
  const DashboardNoDataFailure([super.message = 'No Analytics data yet']);
}
