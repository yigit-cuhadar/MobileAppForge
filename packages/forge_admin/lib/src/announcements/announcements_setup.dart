/// What the announcements page needs of the app.
class AnnouncementsSetup {
  const AnnouncementsSetup({
    required this.functionsRegion,
    required this.sendFunction,
    required this.cancelFunction,
    required this.languages,
    required this.appName,
    required this.opens,
  });

  /// Where the callables are deployed.
  final String functionsRegion;

  /// The callable that sends, tests and schedules an announcement.
  final String sendFunction;

  /// The callable that cancels a scheduled one.
  final String cancelFunction;

  /// The app languages an announcement can go to; the first is the
  /// form's start.
  final Set<String> languages;

  /// The app's name as its users see it.
  final String appName;

  /// The screen tapping an announcement opens, as the form names it.
  final String opens;
}
