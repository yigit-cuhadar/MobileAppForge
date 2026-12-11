/// How a paywall shows its plans: the arms of an A/B test run on Remote
/// Config, each with its Remote Config and analytics [code].
enum PaywallLayout {
  /// One row per plan.
  list('a'),

  /// One card per plan, side by side. The default.
  cards('b'),

  /// The selected plan alone, with a link to the others.
  single('c');

  const PaywallLayout(this.code);

  final String code;
}

/// The Remote Config default of the app's layout key: [PaywallLayout.cards].
const paywallLayoutDefault = 'b';

/// For debug builds: a layout picked in the app, over Remote Config's; null
/// follows Remote Config. In memory until restart.
class PaywallLayoutOverride {
  PaywallLayout? layout;
}
