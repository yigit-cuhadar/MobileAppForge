/// Whether a paywall the app shows by itself shows now: only to a user
/// known not to be entitled ([entitled] false; null while unknown) whose
/// record of moments shown is known ([seen] non-null) and, for a moment
/// shown once per user ([once] non-null), who has not had it yet.
bool paywallMomentDue<T extends Object>(
  T? once, {
  required bool? entitled,
  required Set<T>? seen,
}) => entitled == false && seen != null && !seen.contains(once);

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
