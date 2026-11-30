import { getAuth } from "firebase-admin/auth";
import { getFirestore } from "firebase-admin/firestore";
import { getStorage } from "firebase-admin/storage";
import {
  CallableRequest,
  HttpsError,
  onCall,
} from "firebase-functions/v2/https";
import { logger } from "firebase-functions/v2";

import { defineSecret } from "firebase-functions/params";

import {
  AppleError,
  AppleSignIn,
  appleClientSecret,
  revokeAppleCode,
} from "./apple";
import { PremiumData } from "./revenuecat";

/** How recent a sign-in must be to delete an account that has one. */
export const RECENT_SIGN_IN_SECONDS = 5 * 60;

/**
 * `details.reason` of a refusal, which the app maps on (never the message):
 * sign in again first, the data is gone but the sign-in is left, so call
 * again to finish, or Apple did not revoke the app's tokens, so nothing was
 * deleted.
 */
export const Reason = {
  recentSignIn: "recent-sign-in",
  signInNotDeleted: "sign-in-not-deleted",
  appleRevokeFailed: "apple-revoke-failed",
} as const;

/** Where an account's data is, as the app keeps it. */
export interface AccountData extends PremiumData {
  /** The user's document, deleted with every subcollection. */
  userDocument(uid: string): string;
  /** The prefix of the user's files in the default Storage bucket. */
  userFiles(uid: string): string;
}

/** What is deleted for a user; each step does nothing when already done. */
export interface AccountStore {
  /** [AccountData.userDocument] with every subcollection. */
  deleteUserDocuments(uid: string): Promise<void>;
  /** The user's entitlement. */
  deleteEntitlement(uid: string): Promise<void>;
  /**
   * Clears the uid from the user's revenue events, which the Dashboard
   * keeps for its revenue sums.
   */
  unlinkRevenueEvents(uid: string): Promise<void>;
  /** Everything in Storage under [AccountData.userFiles]. */
  deleteFiles(uid: string): Promise<void>;
  deleteAuthUser(uid: string): Promise<void>;
}

type CallerAuth = CallableRequest["auth"];

/**
 * Deletes the caller's account. Data and files go first and the sign-in
 * last, so after a partial failure the user can still call again; every
 * step succeeds when there is nothing left to delete.
 *
 * A guest has no credential to sign in again with, so only an account with
 * one must have signed in within [RECENT_SIGN_IN_SECONDS].
 *
 * With an Apple authorization code ([appleCode], from the app's fresh Apple
 * sign-in), the app's Apple tokens are revoked first (App Store 5.1.1(v));
 * when Apple refuses, nothing is deleted.
 */
export async function deleteAccountOf(
  auth: CallerAuth,
  appleCode: unknown,
  store: AccountStore,
  revokeApple: (code: string) => Promise<void>,
  nowSeconds: number,
): Promise<void> {
  if (!auth) throw new HttpsError("unauthenticated", "Sign in first.");
  if (
    appleCode !== undefined &&
    (typeof appleCode !== "string" || appleCode === "")
  ) {
    throw new HttpsError("invalid-argument", "appleCode must be a string.");
  }
  const { uid, token } = auth;
  const guest = token.firebase?.sign_in_provider === "anonymous";
  if (!guest && nowSeconds - token.auth_time > RECENT_SIGN_IN_SECONDS) {
    throw new HttpsError("failed-precondition", "Sign in again first.", {
      reason: Reason.recentSignIn,
    });
  }
  if (appleCode !== undefined) {
    try {
      await revokeApple(appleCode);
    } catch (error) {
      logger.error(
        "Apple revocation failed, nothing deleted",
        error instanceof AppleError
          ? {
              uid,
              endpoint: error.endpoint,
              status: error.status,
              body: error.body,
            }
          : { uid, error: String(error) },
      );
      throw new HttpsError(
        "failed-precondition",
        "Apple did not revoke the sign-in.",
        { reason: Reason.appleRevokeFailed },
      );
    }
  }
  await deleteUserData(uid, store);
  logger.info("account deleted", { uid });
}

/**
 * Deletes [uid]'s data, files and sign-in, the sign-in last, so after a
 * partial failure a call again finishes; every step succeeds when there is
 * nothing left. Also behind the panel's `adminDeleteUser`.
 */
export async function deleteUserData(
  uid: string,
  store: AccountStore,
): Promise<void> {
  await Promise.all([
    store.deleteUserDocuments(uid),
    store.deleteEntitlement(uid),
    store.unlinkRevenueEvents(uid),
    store.deleteFiles(uid),
  ]);
  try {
    await store.deleteAuthUser(uid);
  } catch (error) {
    logger.error("data deleted, sign-in left", { uid, error: String(error) });
    throw new HttpsError("internal", "The sign-in was not deleted.", {
      reason: Reason.signInNotDeleted,
    });
  }
  // A RevenueCat event that found the user just before the sign-in went may
  // have written the entitlement or a revenue event again; the webhook
  // skips users Auth no longer has, so one more pass leaves nothing behind.
  const late = await Promise.allSettled([
    store.deleteEntitlement(uid),
    store.unlinkRevenueEvents(uid),
  ]);
  for (const result of late) {
    if (result.status === "rejected") {
      logger.error("data left after deletion", {
        uid,
        error: String(result.reason),
      });
    }
  }
}

/** The part of a Storage bucket [deleteUserFiles] uses. */
export interface Bucket {
  deleteFiles(query: { prefix: string }): Promise<unknown>;
}

/**
 * Deletes everything under [prefix] in the default bucket. A project
 * without one (no file was ever stored) has nothing to delete: logged, not
 * failed.
 */
export async function deleteUserFiles(
  bucket: () => Bucket,
  uid: string,
  prefix: string,
): Promise<void> {
  try {
    await bucket().deleteFiles({ prefix });
  } catch (error) {
    if (!isMissingBucket(error)) throw error;
    logger.warn("no default bucket; no files to delete", { uid });
  }
}

const isMissingBucket = (error: unknown): boolean => {
  const { code, message } = error as { code?: unknown; message?: unknown };
  // 404: the bucket does not exist; the message: none is configured.
  return (
    code === 404 ||
    (typeof message === "string" && message.includes("Bucket name"))
  );
};

/** The Admin SDK behind [AccountStore], on [data]. */
export const firebaseAccountStore = (data: AccountData): AccountStore => ({
  async deleteUserDocuments(uid) {
    const db = getFirestore();
    await db.recursiveDelete(db.doc(data.userDocument(uid)));
  },
  async deleteEntitlement(uid) {
    await getFirestore().collection(data.entitlements).doc(uid).delete();
  },
  async unlinkRevenueEvents(uid) {
    const db = getFirestore();
    const events = await db
      .collection(data.revenueEvents)
      .where("appUserId", "==", uid)
      .get();
    await Promise.all(
      events.docs.map((doc) => doc.ref.update({ appUserId: null })),
    );
  },
  deleteFiles: (uid) =>
    deleteUserFiles(() => getStorage().bucket(), uid, data.userFiles(uid)),
  async deleteAuthUser(uid) {
    try {
      await getAuth().deleteUser(uid);
    } catch (error) {
      if ((error as { code?: string }).code !== "auth/user-not-found") {
        throw error;
      }
    }
  },
});

export interface DeleteAccountConfig {
  region: string;
  account: AccountData;
  /**
   * The app's Sign in with Apple, whose tokens are revoked before deleting;
   * absent for an app without it, where an Apple code is refused and
   * nothing is deleted.
   */
  apple?: AppleSignIn;
}

/** The callable deleting the caller's account ([deleteAccountOf]). */
export function deleteAccountFunction(config: DeleteAccountConfig) {
  const { region, account, apple } = config;
  const appleKey = apple && defineSecret(apple.keySecret);
  return onCall({ region, secrets: appleKey ? [appleKey] : [] }, (request) => {
    const nowSeconds = Math.floor(Date.now() / 1000);
    return deleteAccountOf(
      request.auth,
      (request.data as { appleCode?: unknown } | null)?.appleCode,
      firebaseAccountStore(account),
      async (code) => {
        if (!apple || !appleKey) {
          throw new Error("Sign in with Apple is not configured");
        }
        await revokeAppleCode(
          apple.clientId,
          code,
          appleClientSecret(apple, appleKey.value(), nowSeconds),
          fetch,
        );
      },
      nowSeconds,
    );
  });
}
