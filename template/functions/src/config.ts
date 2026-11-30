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
 * Deletion first revokes the app's Sign in with Apple (App Store
 * 5.1.1(v)) with a client secret signed by the Sign in with Apple key,
 * whose .p8 is the `APPLE_SIGN_IN_KEY` secret. The client is the iOS
 * bundle id. FILL IN the team and key ids (workflow/build.md, Scaffold);
 * until then an Apple user's deletion is refused and nothing is deleted.
 */
export const deleteAccountConfig: DeleteAccountConfig = {
  region: REGION,
  account,
  apple: {
    teamId: "FILL_IN_APPLE_TEAM_ID",
    keyId: "FILL_IN_SIGN_IN_WITH_APPLE_KEY_ID",
    clientId: "{{BUNDLE_ID}}",
    keySecret: "APPLE_SIGN_IN_KEY",
  },
};

/** A guest unused for 90 days is deleted, every night. */
export const guestCleanupConfig: GuestCleanupConfig = {
  region: REGION,
  account,
  retentionDays: 90,
  schedule: "30 3 * * *",
  timeZone: "Etc/UTC",
};
