import 'domain/app_settings.dart';

/// What the App settings page needs of the app: where forge_functions'
/// `app_settings` callables are, and the Remote Config keys they edit.
class AppSettingsSetup {
  const AppSettingsSetup({
    required this.functionsRegion,
    required this.getFunction,
    required this.publishFunction,
    required this.historyFunction,
    required this.groups,
    required this.fetchInterval,
  });

  /// Where the callables are deployed.
  final String functionsRegion;

  /// Reads the keys' values and the template's version.
  final String getFunction;

  /// Publishes changed defaults as a new version.
  final String publishFunction;

  /// Lists the latest versions.
  final String historyFunction;

  /// The keys, as the page groups them, in page order: the keys the
  /// functions are configured with.
  final List<SettingGroup> groups;

  /// How long a published version may take to reach apps: their release
  /// builds' minimum fetch interval.
  final Duration fetchInterval;

  /// Every key, in page order.
  List<SettingSpec> get specs => [for (final group in groups) ...group.specs];
}
