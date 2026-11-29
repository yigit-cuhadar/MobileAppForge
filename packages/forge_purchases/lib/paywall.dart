/// The paywall's pure-Dart pieces, for code that must not pull in the
/// store SDKs (e.g. an admin build): [PaywallLayout] and the paywall
/// moments. `forge_purchases.dart` exports them too.
library;

export 'src/domain/paywall_layout.dart';
export 'src/domain/paywall_moment.dart';
