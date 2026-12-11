import { UserRecord, getAuth } from "firebase-admin/auth";
import { Timestamp, getFirestore } from "firebase-admin/firestore";

import { AccountData, firebaseAccountStore } from "../delete_account";
import { PremiumGrants } from "../revenuecat_customers";
import { firebaseEntitlementStore } from "../revenuecat_webhook";
import {
  AuthUser,
  DeviceDoc,
  UserDirectory,
  UserExtras,
  UsersDeps,
} from "./users";

const millisOf = (value: string | undefined): number | null => {
  const millis = value ? Date.parse(value) : NaN;
  return Number.isNaN(millis) ? null : millis;
};

const authUser = (record: UserRecord): AuthUser => ({
  uid: record.uid,
  email: record.email ?? null,
  providers: record.providerData.map((p) => p.providerId),
  createdAtMillis: millisOf(record.metadata.creationTime) ?? 0,
  lastActiveAtMillis:
    millisOf(record.metadata.lastRefreshTime ?? undefined) ??
    millisOf(record.metadata.lastSignInTime),
  admin: record.customClaims?.admin === true,
});

const missing = (error: unknown) =>
  (error as { code?: string }).code === "auth/user-not-found";

const timestampMillis = (value: unknown): number | null =>
  value instanceof Timestamp ? value.toMillis() : null;

/** [UserDirectory] on the Admin SDK, with the app's [data]. */
export const firebaseUserDirectory = (
  data: Pick<UsersData, "account" | "devices">,
): UserDirectory => {
  const auth = getAuth();
  const db = getFirestore();
  const lookup = async (find: () => Promise<UserRecord>) => {
    try {
      return authUser(await find());
    } catch (error) {
      if (missing(error)) return null;
      throw error;
    }
  };
  const devices = (uid: string) =>
    db.collection(data.devices(uid)).orderBy("lastSeenAt", "desc");
  return {
    async allUsers() {
      const users: AuthUser[] = [];
      let pageToken: string | undefined;
      do {
        const page = await auth.listUsers(1000, pageToken);
        users.push(...page.users.map(authUser));
        pageToken = page.pageToken;
      } while (pageToken);
      return users;
    },
    user: (uid) => lookup(() => auth.getUser(uid)),
    userByEmail: (email) => lookup(() => auth.getUserByEmail(email)),
    async setAdmin(uid, admin) {
      const claims = { ...(await auth.getUser(uid)).customClaims };
      if (admin) claims.admin = true;
      else delete claims.admin;
      await auth.setCustomUserClaims(uid, claims);
    },
    async serverPremium(uids) {
      if (uids.length === 0) return new Map();
      const docs = await db.getAll(
        ...uids.map((uid) => db.collection(data.account.entitlements).doc(uid)),
      );
      return new Map(
        docs
          .filter((doc) => doc.exists)
          .map((doc) => [
            doc.id,
            {
              premium: doc.get("premium") === true,
              expiresAtMillis: timestampMillis(doc.get("expiresAt")),
              productId: doc.get("productId") ?? null,
              // 0 is the record's "no event yet" (a sync or a grant).
              lastEventMillis: doc.get("lastEventMs") || null,
            },
          ]),
      );
    },
    async devices(uid) {
      const docs = await devices(uid).get();
      return docs.docs.map(
        (doc): DeviceDoc => ({
          model: doc.get("model") ?? "",
          platform: doc.get("platform") ?? "",
          osVersion: doc.get("osVersion") ?? "",
          appVersion: doc.get("appVersion") ?? "",
          lastSeenMillis: timestampMillis(doc.get("lastSeenAt")),
        }),
      );
    },
    async lastPlatforms(uids) {
      const latest = await Promise.all(
        uids.map((uid) => devices(uid).limit(1).get()),
      );
      return new Map(
        uids.flatMap((uid, i): [string, string][] => {
          const platform = latest[i].docs[0]?.get("platform");
          return typeof platform === "string" ? [[uid, platform]] : [];
        }),
      );
    },
  };
};

/** The app's data the Users pages read and delete. */
export interface UsersData {
  account: AccountData;
  /**
   * The collection of a user's devices, each with `model`, `platform`,
   * `osVersion`, `appVersion` and `lastSeenAt`.
   */
  devices(uid: string): string;
  /** What the app adds to the pages; made for each call. */
  extras(): UserExtras;
}

/**
 * [UsersDeps] on this project's Auth and Firestore, and RevenueCat's
 * [grants] when the app has RevenueCat.
 */
export const liveUsersDeps = (
  data: UsersData,
  grants: PremiumGrants | null,
): UsersDeps => ({
  directory: firebaseUserDirectory(data),
  extras: data.extras(),
  grants,
  entitlements: firebaseEntitlementStore(
    getFirestore(),
    getAuth(),
    data.account,
  ),
  account: firebaseAccountStore(data.account),
  nowMillis: Date.now(),
});
