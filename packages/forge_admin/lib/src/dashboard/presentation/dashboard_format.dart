import 'package:forge_core/forge_core.dart';
import 'package:intl/intl.dart';

import '../../shell/admin_text.dart';
import '../domain/dashboard.dart';

/// What stands for an unknown number.
const unknownLabel = '—';

final _day = DateFormat('yyyy-MM-dd');
final _time = DateFormat('yyyy-MM-dd HH:mm');
final _shortDay = DateFormat('MMM d');
final _count = NumberFormat('#,##0.#');
final _share = NumberFormat('0.#');

String dayLabel(DateTime day) => _day.format(day);

String shortDayLabel(DateTime day) => _shortDay.format(day);

/// A moment in the admin's zone, to the minute.
String timeLabel(DateTime at) => _time.format(at.toLocal());

String billingKindLabel(BillingKind kind) => switch (kind) {
  BillingKind.refund => 'Refund',
  BillingKind.billingIssue => 'Billing issue',
  BillingKind.unknown => unknownLabel,
};

String countLabel(num? value) =>
    value == null ? unknownLabel : _count.format(value);

/// A share from 0 to 1 as a percentage.
String shareLabel(double? value) =>
    value == null ? unknownLabel : '${_share.format(value * 100)}%';

/// RevenueCat reports in USD when it does not say.
String moneyLabel(double? value, String? currency) => value == null
    ? unknownLabel
    : NumberFormat.simpleCurrency(name: currency ?? 'USD').format(value);

String tileFigure(DashboardTile tile, double? value, {String? currency}) =>
    switch (tile.kind) {
      TileKind.money => moneyLabel(value, currency),
      TileKind.share => shareLabel(value),
      TileKind.count => countLabel(value),
    };

/// The change against the period before: "▲ 8%" for a count, "▲ 2 pts"
/// for a share; [good] when it rose (higher is better for every tile),
/// null when it held. Null when either side is unknown, or a count rose
/// from zero.
({String text, bool? good})? tileChange(DashboardTile tile, TileValue tv) {
  final value = tv.value;
  final previous = tv.previous;
  if (value == null || previous == null) return null;
  final String amount;
  final double rounded;
  if (tile.kind == TileKind.share) {
    rounded = double.parse(((value - previous) * 100).toStringAsFixed(1));
    amount = '${_share.format(rounded.abs())} pts';
  } else {
    if (previous == 0) return value == 0 ? (text: '0%', good: null) : null;
    rounded = ((value - previous) / previous * 100).roundToDouble();
    amount = '${rounded.abs().toStringAsFixed(0)}%';
  }
  if (rounded == 0) return (text: amount, good: null);
  return rounded > 0
      ? (text: '▲ $amount', good: true)
      : (text: '▼ $amount', good: false);
}

String dashboardFailureText(Failure failure) => switch (failure) {
  DashboardNoDataFailure() =>
    'No Analytics data yet: the first export arrives within a day of linking.',
  ValidationFailure(:final message) => message,
  NotFoundFailure() =>
    'The dashboard functions are not deployed on this project.',
  _ => adminFailureMessage(failure),
};
