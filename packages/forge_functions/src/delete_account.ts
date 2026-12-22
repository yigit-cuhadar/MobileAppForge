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
 * sign in again first; data was deleted but the sign-in is left, so call
 * again to finish; Apple did not revoke the app's tokens, so this call
 * deleted nothing; or it failed before it deleted anything. With
 * [appleRevokeFailed], `details.invalidGrant` says whether Apple refused
 * the code itself: used before, by a call whose answer was lost, or expired.
 */
export const Reason = {
  recentSignIn: "recent-sign-in",
  signInNotDeleted: "sign-in-not-deleted",
  appleRevokeFailed: "apple-revoke-failed",
  nothingDeleted: "nothing-deleted",
} as const;

/** Where an account's data is, as the app keeps it. */
export interface AccountData extends PremiumData {
  /** The user's document, deleted with every subcollection. */
  userDocument(uid: string): string;
  /** The prefix of the user's files in the default Storage bucket. */
  userFiles(uid: string): string;
  /** The user's files in the project's other buckets, by bucket name. */
  otherFiles?(uid: string): { bucket: string; prefix: string }[];
}

/** What is deleted for a user; each step does nothing when already done. */
export interface AccountStore {
  /** Whether Auth has the user. */
  userExists(uid: string): Promise<boolean>;
  /** [AccountData.userDocument] with every subcollection. */
  deleteUserDocuments(uid: string): Promise<void>;
  /** The user's entitlement. */
  deleteEntitlement(uid: string): Promise<void>;
  /**
   * Clears the uid from the user's revenue events, which the Dashboard
   * keeps for its revenue sums.
   */
  unlinkRevenueEvents(uid: string): Promise<void>;
  /**
   * Everything in Storage under [AccountData.userFiles] and
   * [AccountData.otherFiles].
   */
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
 *
 * Auth no longer having the user means an earlier call finished without its
 * answer arriving: neither a recent sign-in nor an unused code can be had
 * then, so neither is asked for, and what is left is deleted.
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
  try {
    if (await store.userExists(uid)) {
      const guest = token.firebase?.sign_in_provider === "anonymous";
      if (!guest && nowSeconds - token.auth_time > RECENT_SIGN_IN_SECONDS) {
        throw new HttpsError("failed-precondition", "Sign in again first.", {
          reason: Reason.recentSignIn,
        });
      }
      if (appleCode !== undefined) await revoke(uid, appleCode, revokeApple);
    }
    await deleteUserData(uid, store);
  } catch (error) {
    if (error instanceof HttpsError) throw error;
    // Said outright: without a reason the app cannot tell this from a call
    // that died on the way.
    logger.error("account not deleted", { uid, error: String(error) });
    throw new HttpsError("internal", "Nothing was deleted.", {
      reason: Reason.nothingDeleted,
    });
  }
  logger.info("account deleted", { uid });
}

/** Revokes with [code] at Apple; a refusal is logged with Apple's answer. */
async function revoke(
  uid: string,
  code: string,
  revokeApple: (code: string) => Promise<void>,
): Promise<void> {
  try {
    await revokeApple(code);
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
      {
        reason: Reason.appleRevokeFailed,
        invalidGrant: error instanceof AppleError && error.invalidGrant,
      },
    );
  }
}

/**
 * Deletes [uid]'s data, files and sign-in, the sign-in last, so after a
 * partial failure a call again finishes; every step succeeds when there is
 * nothing left. The entitlement goes first: one document, so its failure
 * means nothing was deleted, while any later one is refused with
 * [Reason.signInNotDeleted], once every step has succeeded or failed. A
 * failed step may still be deleting single files or unlinking single events
 * then; a call again meets nothing worse than them being gone. Also behind
 * the panel's `adminDeleteUser`.
 */
export async function deleteUserData(
  uid: string,
  store: AccountStore,
): Promise<void> {
  await store.deleteEntitlement(uid);
  const steps = await Promise.allSettled([
    store.deleteUserDocuments(uid),
    store.unlinkRevenueEvents(uid),
    store.deleteFiles(uid),
  ]);
  const errors = steps.flatMap((step) =>
    step.status === "rejected" ? [step.reason] : [],
  );
  if (errors.length === 0) {
    await store.deleteAuthUser(uid).catch((error) => errors.push(error));
  }
  if (errors.length > 0) {
    logger.error("account deleted in part, sign-in left", {
      uid,
      errors: errors.map(String),
    });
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
  /** With [force] a failing file does not stop the others. */
  deleteFiles(query: { prefix: string; force: boolean }): Promise<unknown>;
}

/**
 * Deletes everything under [prefix] in [bucket]. A missing bucket (the
 * default one exists only once a file was stored) has nothing to delete,
 * nor has a file that another run (a retry while the first still runs)
 * deleted meanwhile: logged, not failed.
 */
export async function deleteUserFiles(
  bucket: () => Bucket,
  uid: string,
  prefix: string,
): Promise<void> {
  try {
    await bucket().deleteFiles({ prefix, force: true });
  } catch (error) {
    // With `force`, every failed file's error in one array.
    const errors: unknown[] = Array.isArray(error) ? error : [error];
    const failure = errors.find((e) => !isMissing(e));
    if (failure !== undefined) throw failure;
    logger.warn("no bucket, or files already gone", { uid, prefix });
  }
}

/**
 * Deletes [uid]'s files in every bucket [data] names; [bucket] gives the
 * default bucket without a name.
 */
export async function deleteAllUserFiles(
  bucket: (name?: string) => Bucket,
  data: AccountData,
  uid: string,
): Promise<void> {
  await Promise.all([
    deleteUserFiles(() => bucket(), uid, data.userFiles(uid)),
    ...(data.otherFiles?.(uid) ?? []).map((files) =>
      deleteUserFiles(() => bucket(files.bucket), uid, files.prefix),
    ),
  ]);
}

const isMissing = (error: unknown): boolean => {
  const { code, message } = error as { code?: unknown; message?: unknown };
  // 404: no such bucket or file; the message: no bucket is configured.
  return (
    code === 404 ||
    (typeof message === "string" && message.includes("Bucket name"))
  );
};

const isUserNotFound = (error: unknown): boolean =>
  (error as { code?: string }).code === "auth/user-not-found";

/** The Admin SDK behind [AccountStore], on [data]. */
export const firebaseAccountStore = (data: AccountData): AccountStore => ({
  async userExists(uid) {
    try {
      await getAuth().getUser(uid);
      return true;
    } catch (error) {
      if (isUserNotFound(error)) return false;
      throw error;
    }
  },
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
    deleteAllUserFiles((name) => getStorage().bucket(name), data, uid),
  async deleteAuthUser(uid) {
    try {
      await getAuth().deleteUser(uid);
    } catch (error) {
      if (!isUserNotFound(error)) throw error;
    }
  },
});

export interface DeleteAccountConfig {
  region: string;
  account: AccountData;
  apple: AppleSignIn;
}

/** The callable deleting the caller's account ([deleteAccountOf]). */
export function deleteAccountFunction(config: DeleteAccountConfig) {
  const { region, account, apple } = config;
  const appleKey = defineSecret(apple.keySecret);
  return onCall({ region, secrets: [appleKey] }, (request) => {
    const nowSeconds = Math.floor(Date.now() / 1000);
    return deleteAccountOf(
      request.auth,
      (request.data as { appleCode?: unknown } | null)?.appleCode,
      firebaseAccountStore(account),
      (code) =>
        revokeAppleCode(
          apple.clientId,
          code,
          appleClientSecret(apple, appleKey.value(), nowSeconds),
          fetch,
        ),
      nowSeconds,
    );
  });
}
