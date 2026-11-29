/// Whether a paywall the app shows by itself shows now: only to a user
/// known not to be entitled ([entitled] false; null while unknown) who has
/// not had this moment yet ([shown] false; null while the record of shown
/// moments is unknown). A moment that is not once per user passes false.
///
/// The app looks the moment up in its own record, typed as it is, so a
/// moment can never be checked against a record of another type.
bool paywallMomentDue({required bool? entitled, required bool? shown}) =>
    entitled == false && shown == false;

/// Whether the [count]th time of something offers the paywall when it is
/// offered [every] times apart from the first: with 3, the 1st, 4th, 7th
/// and so on; never when the count is not known.
bool paywallDueEvery(int? count, int every) =>
    count != null && count % every == 1;

/// The store setup's offering metadata key that makes the paywall hard.
const dismissibleKey = 'dismissible';

/// Whether the offering's [metadata] lets its paywall be closed: true
/// unless [dismissibleKey] is false (a JSON bool, or the string "false").
bool offeringDismissible(Map<String, Object?> metadata) {
  final value = metadata[dismissibleKey];
  return value != false && value != 'false';
}
