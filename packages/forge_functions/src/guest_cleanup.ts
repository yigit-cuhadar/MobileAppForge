import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/v2";
import { onSchedule } from "firebase-functions/v2/scheduler";

import {
  AccountData,
  AccountStore,
  deleteUserData,
  firebaseAccountStore,
} from "./delete_account";

/** At most this many guests are deleted per run, to stay in the timeout. */
export const MAX_DELETIONS_PER_RUN = 500;

const DAY_MS = 24 * 60 * 60 * 1000;

/** What the cleanup needs to know of a sign-in. */
export interface SignIn {
  uid: string;
  /** Linked providers (email, Google, Apple); none for a guest. */
  providerCount: number;
  /** The last time the app used the sign-in, in milliseconds. */
  lastActiveMs: number;
}

/** The sign-ins, a page at a time, and who has a purchase on record. */
export interface GuestDirectory {
  page(pageToken?: string): Promise<{ users: SignIn[]; pageToken?: string }>;
  /** `entitlements/{uid}` exists: the guest bought or was granted Premium. */
  hasEntitlement(uid: string): Promise<boolean>;
}

/** A guest (no provider) the app has not used for [retentionDays]. */
export const isStaleGuest = (
  user: SignIn,
  nowMs: number,
  retentionDays: number,
): boolean =>
  user.providerCount === 0 &&
  user.lastActiveMs < nowMs - retentionDays * DAY_MS;

/**
 * Deletes every guest unused for [retentionDays] with no entitlement on
 * record, its data and
 * files as an account deletion does, up to [MAX_DELETIONS_PER_RUN]; the
 * rest wait for the next run. One that fails is logged and left for the
 * next run. Returns how many were deleted.
 */
export async function cleanUpGuests(
  directory: GuestDirectory,
  store: AccountStore,
  nowMs: number,
  retentionDays: number,
): Promise<{ deleted: number; failed: number }> {
  let deleted = 0;
  let failed = 0;
  let pageToken: string | undefined;
  do {
    const page = await directory.page(pageToken);
    for (const user of page.users) {
      if (deleted + failed >= MAX_DELETIONS_PER_RUN) {
        return { deleted, failed };
      }
      if (!isStaleGuest(user, nowMs, retentionDays)) continue;
      if (await directory.hasEntitlement(user.uid)) continue;
      try {
        await deleteUserData(user.uid, store);
        deleted++;
      } catch (error) {
        failed++;
        logger.error("guest not deleted", {
          uid: user.uid,
          error: String(error),
        });
      }
    }
    pageToken = page.pageToken;
  } while (pageToken);
  return { deleted, failed };
}

/** The Admin SDK behind [GuestDirectory]; [entitlements] by uid. */
export const firebaseGuestDirectory = (
  entitlements: string,
): GuestDirectory => ({
  async page(pageToken) {
    const result = await getAuth().listUsers(1000, pageToken);
    return {
      users: result.users.map((user) => ({
        uid: user.uid,
        providerCount: user.providerData.length,
        // The ID token refreshes hourly while the app runs, so this is the
        // last use; a sign-in that never refreshed falls back to its start.
        lastActiveMs: Date.parse(
          user.metadata.lastRefreshTime ??
            user.metadata.lastSignInTime ??
            user.metadata.creationTime,
        ),
      })),
      pageToken: result.pageToken,
    };
  },
  async hasEntitlement(uid) {
    const doc = await getFirestore().collection(entitlements).doc(uid).get();
    return doc.exists;
  },
});

export interface GuestCleanupConfig {
  region: string;
  account: AccountData;
  /** A guest unused this many days is deleted. */
  retentionDays: number;
  /** When it runs, as a cron schedule in [timeZone]. */
  schedule: string;
  timeZone: string;
}

/** The scheduled function deleting guests unused for `retentionDays`. */
export function guestCleanupFunction(config: GuestCleanupConfig) {
  const { region, account, retentionDays, schedule, timeZone } = config;
  return onSchedule(
    { region, schedule, timeZone, timeoutSeconds: 540 },
    async () => {
      const result = await cleanUpGuests(
        firebaseGuestDirectory(account.entitlements),
        firebaseAccountStore(account),
        Date.now(),
        retentionDays,
      );
      logger.info("guest cleanup", result);
    },
  );
}
