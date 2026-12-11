/// What the Users pages need of the app: where its admin callables are,
/// and how to read the activity they pass through as it is.
class UsersSetup {
  const UsersSetup({
    required this.functionsRegion,
    required this.listFunction,
    required this.findFunction,
    required this.getFunction,
    this.grantPremiumFunction,
    this.revokePremiumFunction,
    this.syncPremiumFunction,
    required this.setAdminFunction,
    required this.deleteFunction,
    required this.activity,
  }) : assert(
         (grantPremiumFunction == null) == (revokePremiumFunction == null) &&
             (grantPremiumFunction == null) == (syncPremiumFunction == null),
         'All three Premium functions or none',
       );

  /// Where the callables are deployed.
  final String functionsRegion;

  /// Pages sign-ups, newest first, from a cursor.
  final String listFunction;

  /// Finds a uid by email or uid.
  final String findFunction;

  /// Reads one user.
  final String getFunction;

  /// Grants promotional Premium for a duration; null in an app without
  /// RevenueCat, whose pages show no Premium.
  final String? grantPremiumFunction;

  /// Ends promotional Premium now; null exactly when
  /// [grantPremiumFunction] is.
  final String? revokePremiumFunction;

  /// Rewrites the server's Premium record from RevenueCat; null exactly
  /// when [grantPremiumFunction] is.
  final String? syncPremiumFunction;

  /// Grants or removes the admin claim.
  final String setAdminFunction;

  /// Deletes an account and its data.
  final String deleteFunction;
  final UserActivity activity;

  /// Whether the app has RevenueCat: Premium is shown and granted.
  bool get premium => grantPremiumFunction != null;
}

/// The app's reading of a user's activity, which the callables pass
/// through untouched.
abstract interface class UserActivity {
  /// The label of the sign-ups list's activity column, such as "Last
  /// order"; also the header's second fact.
  String get columnLabel;

  /// The column's value: from a row of the list's callable, and from the
  /// user's `activity` for the header.
  String columnValue(Map<Object?, Object?> data);

  /// The Activity section's facts, label and value, from the user's
  /// `activity`; "Last opened the app" follows them.
  List<(String label, String value)> facts(Map<Object?, Object?> activity);

  /// The sentence the delete dialog opens with: deleting [who] and the data
  /// that goes with them.
  String deletes(String who);
}

/// The Users section's routes, which the pages open.
abstract final class UsersRoutes {
  static const users = '/users';
  static String user(String uid) => '$users/${Uri.encodeComponent(uid)}';
}
