import {
  AccountData,
  DeleteAccountConfig,
  GuestCleanupConfig,
} from "forge_functions";

/**
 * The one region every function is deployed to, next to Firestore's
 * location. The app calls callables in the same region
 * (`functionsRegion`, `lib/app/functions_region.dart`).
 */
export const REGION = "europe-west1";

/** Everything of a user's, as `deleteAccount` deletes it. */
const account: AccountData = {
  userDocument: (uid) => `users/${uid}`,
  userFiles: (uid) => `users/${uid}/`,
  // Where forge_purchases' webhook would write; empty until the app sells.
  entitlements: "entitlements",
  revenueEvents: "revenueEvents",
};

/**
 * With Sign in with Apple, add `apple` (team, key, bundle id and the
 * secret holding the key) so deletion revokes it (App Store 5.1.1(v)).
 */
export const deleteAccountConfig: DeleteAccountConfig = {
  region: REGION,
  account,
};

/** A guest unused for 90 days is deleted, every night. */
export const guestCleanupConfig: GuestCleanupConfig = {
  region: REGION,
  account,
  retentionDays: 90,
  schedule: "30 3 * * *",
  timeZone: "Etc/UTC",
};
