import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { isDeepStrictEqual } from "node:util";

import { HttpsError } from "firebase-functions/v2/https";

import { AccountStore } from "../delete_account";
import {
  Customer,
  PremiumGrants,
  RevenueCatError,
} from "../revenuecat_customers";
import {
  EntitlementStore,
  NEVER_EXPIRES_MS,
  StoredEntitlement,
} from "../revenuecat_webhook";
import {
  AuthUser,
  DeviceDoc,
  PAGE_SIZE,
  Reason,
  ServerPremium,
  UserDirectory,
  UserExtras,
  UsersDeps,
  deleteUser,
  findUser,
  getUser,
  grantEnd,
  grantPremium,
  listUsers,
  revokePremium,
  setAdmin,
  syncPremium,
} from "./users";

const now = Date.UTC(2026, 10, 21, 12);
const day = 24 * 60 * 60 * 1000;

type Auth = Parameters<typeof listUsers>[0];

const caller = (claims: Record<string, unknown> = { admin: true }): Auth =>
  ({ uid: "admin1", token: claims, rawToken: "" }) as unknown as Auth;

const user = (uid: string, overrides: Partial<AuthUser> = {}): AuthUser => ({
  uid,
  email: `${uid}@example.com`,
  providers: ["password"],
  createdAtMillis: now - day,
  lastActiveAtMillis: now,
  admin: false,
  ...overrides,
});

const customer: Customer = {
  premium: { expiresAtMillis: now + day },
  subscriptions: [],
};

const iphone: DeviceDoc = {
  model: "iPhone15,2",
  platform: "ios",
  osVersion: "18.1",
  appVersion: "1.0.0+12",
  lastSeenMillis: now,
};

/** Auth, Firestore and RevenueCat in memory, recording every change. */
function fakeDeps(
  users: AuthUser[],
  options: {
    premium?: Map<string, ServerPremium>;
    lastSessions?: Map<string, number>;
    platforms?: Map<string, string>;
    customer?: () => Promise<Customer | null>;
    grantError?: Error;
    /** `entitlements` by uid. */
    stored?: Map<string, StoredEntitlement>;
    /** An app without RevenueCat. */
    noRevenueCat?: boolean;
  } = {},
) {
  const changes: string[] = [];
  const byUid = new Map(users.map((u) => [u.uid, u]));
  const directory: UserDirectory = {
    allUsers: async () => [...users],
    user: async (uid) => byUid.get(uid) ?? null,
    userByEmail: async (email) =>
      users.find((u) => u.email === email) ?? null,
    async setAdmin(uid, admin) {
      changes.push(`admin ${uid} ${admin}`);
    },
    serverPremium: async (uids) =>
      new Map(
        [...(options.premium ?? new Map())].filter(([uid]) =>
          uids.includes(uid),
        ),
      ),
    devices: async () => [iphone],
    lastPlatforms: async () => options.platforms ?? new Map(),
  };
  const grants: PremiumGrants = {
    customer: options.customer ?? (async () => customer),
    async grant(uid, expiresAtMillis) {
      if (options.grantError) throw options.grantError;
      changes.push(`grant ${uid} ${expiresAtMillis}`);
    },
    async revoke(uid) {
      if (options.grantError) throw options.grantError;
      changes.push(`revoke ${uid}`);
    },
  };
  const step = (name: string) => async (uid: string) => {
    changes.push(`${name} ${uid}`);
  };
  const account: AccountStore = {
    userExists: async (uid) => byUid.has(uid),
    deleteUserDocuments: step("documents"),
    deleteEntitlement: step("entitlement"),
    unlinkRevenueEvents: step("revenue"),
    deleteFiles: step("files"),
    deleteAuthUser: step("auth"),
  };
  // The app's own fields: its users' last session and their total.
  const extras: UserExtras = {
    rows: async (uids) =>
      new Map(
        uids.map((uid) => [
          uid,
          { lastSessionMillis: options.lastSessions?.get(uid) ?? null },
        ]),
      ),
    detail: async () => ({ activity: { sessions: 3 } }),
  };
  const stored = options.stored ?? new Map<string, StoredEntitlement>();
  const entitlements: EntitlementStore = {
    userExists: async (uid) => byUid.has(uid),
    async apply(uids, decide) {
      const plan = decide(new Map(uids.map((uid) => [uid, stored.get(uid)])));
      for (const [uid, entitlement] of plan.writes) stored.set(uid, entitlement);
      return plan;
    },
    delete: async (uid) => void stored.delete(uid),
    async deleteIfStill(uid, written) {
      if (isDeepStrictEqual(stored.get(uid), written)) stored.delete(uid);
    },
    record: async () => {},
  };
  const deps: UsersDeps = {
    directory,
    extras,
    grants: options.noRevenueCat ? null : grants,
    entitlements,
    account,
    nowMillis: now,
  };
  return { deps, changes, stored };
}

/** The `details.reason` [work] is refused with. */
async function reasonOf(work: Promise<unknown>): Promise<unknown> {
  try {
    await work;
  } catch (error) {
    assert.ok(error instanceof HttpsError);
    return (error.details as { reason?: unknown } | undefined)?.reason;
  }
  assert.fail("not refused");
}

describe("every function", () => {
  const { deps } = fakeDeps([user("u1")]);
  const calls = [
    (auth: Auth) => listUsers(auth, {}, deps),
    (auth: Auth) => findUser(auth, { query: "u1" }, deps),
    (auth: Auth) => getUser(auth, { uid: "u1" }, deps),
    (auth: Auth) => grantPremium(auth, { uid: "u1", duration: "week" }, deps),
    (auth: Auth) => revokePremium(auth, { uid: "u1" }, deps),
    (auth: Auth) => syncPremium(auth, { uid: "u1" }, deps),
    (auth: Auth) => setAdmin(auth, { uid: "u1", admin: true }, deps),
    (auth: Auth) => deleteUser(auth, { uid: "u1" }, deps),
  ];

  test("refuses a caller without the admin claim", async () => {
    for (const call of calls) {
      assert.equal(await reasonOf(call(caller({}))), "not-admin");
    }
  });

  test("refuses no caller", async () => {
    for (const call of calls) {
      await assert.rejects(call(undefined), { code: "unauthenticated" });
    }
  });
});

describe("listUsers", () => {
  test("pages sign-ups newest first, with Premium and the app's fields", async () => {
    const users = Array.from({ length: PAGE_SIZE + 2 }, (_, i) =>
      user(`u${String(i).padStart(2, "0")}`, { createdAtMillis: now - i }),
    );
    const { deps } = fakeDeps([...users].reverse(), {
      premium: new Map([
        ["u00", premium(now + day)],
        ["u01", premium(now - 1)],
      ]),
      lastSessions: new Map([["u00", now - day]]),
      platforms: new Map([["u00", "android"]]),
    });

    const first = await listUsers(caller(), {}, deps);
    assert.equal(first.users.length, PAGE_SIZE);
    assert.equal(first.users[0].uid, "u00");
    assert.equal(first.users[0].premium, true);
    assert.equal(first.users[0].lastSessionMillis, now - day);
    assert.equal(first.users[1].premium, false, "expired");
    assert.equal(first.users[1].lastSessionMillis, null);
    assert.equal(first.users[0].platform, "android");
    assert.equal(first.users[1].platform, null);
    assert.deepEqual(first.next, {
      createdAtMillis: now - (PAGE_SIZE - 1),
      uid: `u${PAGE_SIZE - 1}`,
    });

    const second = await listUsers(caller(), { cursor: first.next }, deps);
    assert.deepEqual(
      second.users.map((u) => u.uid),
      [`u${PAGE_SIZE}`, `u${PAGE_SIZE + 1}`],
    );
    assert.equal(second.next, null);
  });

  test("orders sign-ups of the same time by uid, across pages", async () => {
    const same = Array.from({ length: PAGE_SIZE + 1 }, (_, i) =>
      user(`s${String(i).padStart(2, "0")}`, { createdAtMillis: now }),
    );
    const { deps } = fakeDeps(same);
    const first = await listUsers(caller(), {}, deps);
    const second = await listUsers(caller(), { cursor: first.next }, deps);
    assert.deepEqual(
      second.users.map((u) => u.uid),
      [`s${PAGE_SIZE}`],
    );
  });

  test("marks a guest, with no email", async () => {
    const { deps } = fakeDeps([user("g", { email: null, providers: [] })]);
    const { users } = await listUsers(caller(), {}, deps);
    assert.equal(users[0].guest, true);
    assert.equal(users[0].email, null);
  });

  test("refuses a cursor that is not one", async () => {
    const { deps } = fakeDeps([]);
    assert.equal(
      await reasonOf(listUsers(caller(), { cursor: { uid: 1 } }, deps)),
      Reason.invalidInput,
    );
  });
});

const premium = (expiresAtMillis: number): ServerPremium => ({
  premium: true,
  expiresAtMillis,
  productId: "monthly",
  lastEventMillis: now - day,
});

describe("findUser", () => {
  const { deps } = fakeDeps([user("u1")]);

  test("finds by email or uid", async () => {
    assert.deepEqual(
      await findUser(caller(), { query: " u1@example.com " }, deps),
      { uid: "u1" },
    );
    assert.deepEqual(await findUser(caller(), { query: "u1" }, deps), {
      uid: "u1",
    });
  });

  test("says when nobody has it", async () => {
    assert.equal(
      await reasonOf(findUser(caller(), { query: "x@example.com" }, deps)),
      Reason.userNotFound,
    );
    assert.equal(
      await reasonOf(findUser(caller(), { query: " " }, deps)),
      Reason.invalidInput,
    );
  });
});

describe("getUser", () => {
  test("joins Auth, Firestore and RevenueCat", async () => {
    const { deps } = fakeDeps([user("u1", { admin: true })], {
      premium: new Map([["u1", premium(now + day)]]),
    });
    const detail = await getUser(caller(), { uid: "u1" }, deps);
    assert.equal(detail.admin, true);
    assert.equal(detail.guest, false);
    assert.deepEqual(detail.server, premium(now + day));
    assert.deepEqual(detail.activity, { sessions: 3 });
    assert.deepEqual(detail.devices, [iphone]);
    assert.deepEqual(detail.revenueCat, customer);
    assert.equal(detail.revenueCatState, "ok");
  });

  test("shows the rest when RevenueCat fails or has no customer", async () => {
    const failing = fakeDeps([user("u1")], {
      customer: async () => {
        throw new RevenueCatError("/customers/u1", 403, "{}");
      },
    });
    const failed = await getUser(caller(), { uid: "u1" }, failing.deps);
    assert.equal(failed.revenueCatState, "failed");
    assert.equal(failed.revenueCat, null);
    assert.equal(failed.server, null);

    const none = fakeDeps([user("u1")], { customer: async () => null });
    const detail = await getUser(caller(), { uid: "u1" }, none.deps);
    assert.equal(detail.revenueCatState, "no-customer");
  });

  test("reports no RevenueCat customer when the app has no RevenueCat", async () => {
    const { deps } = fakeDeps([user("u1")], { noRevenueCat: true });
    const detail = await getUser(caller(), { uid: "u1" }, deps);
    assert.equal(detail.revenueCatState, "no-customer");
    assert.equal(detail.revenueCat, null);
    assert.deepEqual(detail.activity, { sessions: 3 });
  });

  test("refuses an unknown uid", async () => {
    const { deps } = fakeDeps([]);
    assert.equal(
      await reasonOf(getUser(caller(), { uid: "nobody" }, deps)),
      Reason.userNotFound,
    );
    assert.equal(
      await reasonOf(getUser(caller(), { uid: 5 }, deps)),
      Reason.invalidInput,
    );
  });
});

describe("grantEnd", () => {
  test("adds a week, a calendar month or year, or never ends", () => {
    assert.equal(grantEnd("week", now), now + 7 * day);
    assert.equal(grantEnd("month", now), Date.UTC(2026, 11, 21, 12));
    assert.equal(grantEnd("year", now), Date.UTC(2027, 10, 21, 12));
    assert.equal(grantEnd("lifetime", now), NEVER_EXPIRES_MS);
  });
});

describe("grantPremium and revokePremium", () => {
  test("grant RevenueCat's promotional Premium until the duration's end", async () => {
    const { deps, changes } = fakeDeps([user("u1")]);
    const granted = await grantPremium(
      caller(),
      { uid: "u1", duration: "month" },
      deps,
    );
    assert.equal(granted.expiresAtMillis, grantEnd("month", now));
    await revokePremium(caller(), { uid: "u1" }, deps);
    assert.deepEqual(changes, [
      `grant u1 ${grantEnd("month", now)}`,
      "revoke u1",
    ]);
  });

  test("write the server's record from RevenueCat at once", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now });
    let premium: Customer["premium"] = { expiresAtMillis: now + 30 * day };
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => ({ premium, subscriptions: [] }),
    });
    await grantPremium(caller(), { uid: "u1", duration: "month" }, deps);
    assert.deepEqual(stored.get("u1"), {
      premium: true,
      expiresAtMs: now + 30 * day,
      readAtMs: now,
      lastEventMs: 0,
      lastEventIds: [],
    });
    premium = null;
    await revokePremium(caller(), { uid: "u1" }, deps);
    assert.equal(stored.get("u1")?.premium, false);
  });

  test("revoke for a user RevenueCat has never seen ends the record's Premium", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now });
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => null,
      stored: new Map([
        [
          "u1",
          {
            premium: true,
            expiresAtMs: now + day,
            lastEventMs: 0,
            lastEventIds: [],
          },
        ],
      ]),
    });
    await revokePremium(caller(), { uid: "u1" }, deps);
    assert.deepEqual(stored.get("u1"), {
      premium: false,
      expiresAtMs: now,
      readAtMs: now,
      lastEventMs: 0,
      lastEventIds: [],
    });
  });

  test("a failed read after the change still succeeds", async () => {
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => {
        throw new RevenueCatError("/customers/u1", 500, "");
      },
    });
    await grantPremium(caller(), { uid: "u1", duration: "week" }, deps);
    assert.equal(stored.size, 0);
  });

  test("refuse another duration or an unknown user", async () => {
    const { deps, changes } = fakeDeps([user("u1")]);
    assert.equal(
      await reasonOf(
        grantPremium(caller(), { uid: "u1", duration: "day" }, deps),
      ),
      Reason.invalidInput,
    );
    assert.equal(
      await reasonOf(
        grantPremium(caller(), { uid: "u2", duration: "week" }, deps),
      ),
      Reason.userNotFound,
    );
    assert.equal(
      await reasonOf(revokePremium(caller(), { uid: "u2" }, deps)),
      Reason.userNotFound,
    );
    assert.deepEqual(changes, []);
  });

  test("refuse when the app has no RevenueCat", async () => {
    const { deps, changes } = fakeDeps([user("u1")], { noRevenueCat: true });
    for (const work of [
      grantPremium(caller(), { uid: "u1", duration: "week" }, deps),
      revokePremium(caller(), { uid: "u1" }, deps),
      syncPremium(caller(), { uid: "u1" }, deps),
    ]) {
      await assert.rejects(work, (error: HttpsError) => {
        assert.equal(error.code, "failed-precondition");
        assert.deepEqual(error.details, { reason: Reason.noRevenueCat });
        return true;
      });
    }
    assert.deepEqual(changes, []);
  });

  test("carry RevenueCat's status when it refuses", async () => {
    const { deps } = fakeDeps([user("u1")], {
      grantError: new RevenueCatError("/x", 403, "{}"),
    });
    for (const work of [
      grantPremium(caller(), { uid: "u1", duration: "week" }, deps),
      revokePremium(caller(), { uid: "u1" }, deps),
    ]) {
      await assert.rejects(work, (error: HttpsError) => {
        assert.equal(error.code, "unavailable");
        assert.deepEqual(error.details, {
          reason: Reason.revenueCatFailed,
          status: 403,
        });
        return true;
      });
    }
  });
});

describe("syncPremium", () => {
  test("rewrites the record from RevenueCat, keeping the event order", async () => {
    const { deps, stored } = fakeDeps([user("u1")], {
      stored: new Map([
        [
          "u1",
          {
            premium: false,
            expiresAtMs: now - day,
            productId: "monthly",
            lastEventMs: now - day,
            lastEventIds: ["e1"],
          },
        ],
      ]),
      customer: async () => ({
        premium: { expiresAtMillis: now + day },
        subscriptions: [
          {
            store: "play_store",
            status: "active",
            givesAccess: true,
            productId: "yearly",
            periodEndsAtMillis: now + day,
            autoRenewal: "will_renew",
          },
        ],
      }),
    });
    assert.deepEqual(await syncPremium(caller(), { uid: "u1" }, deps), {
      server: {
        premium: true,
        expiresAtMillis: now + day,
        productId: "yearly",
        lastEventMillis: now - day,
      },
    });
    assert.deepEqual(stored.get("u1")?.lastEventIds, ["e1"]);
  });

  test("no Premium anywhere writes nothing", async () => {
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => null,
    });
    assert.deepEqual(await syncPremium(caller(), { uid: "u1" }, deps), {
      server: null,
    });
    assert.equal(stored.size, 0);
  });

  test("a read begun before the record's does not replace it", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now });
    const newer: StoredEntitlement = {
      premium: true,
      expiresAtMs: now + day,
      productId: "monthly",
      readAtMs: now + 1000,
      lastEventMs: now - day,
      lastEventIds: ["e1"],
    };
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => {
        // The webhook writes a purchase while this read is on its way.
        stored.set("u1", newer);
        return null;
      },
    });
    const { server } = await syncPremium(caller(), { uid: "u1" }, deps);
    assert.equal(server?.premium, true);
    assert.deepEqual(stored.get("u1"), newer);
  });

  test("an account deleted meanwhile gets no record", async () => {
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => {
        deps.entitlements.userExists = async () => false;
        return customer;
      },
    });
    assert.deepEqual(await syncPremium(caller(), { uid: "u1" }, deps), {
      server: null,
    });
    assert.equal(stored.size, 0);
  });

  test("Auth failing after the write leaves no new record, and keeps an old one", async () => {
    const before: StoredEntitlement = {
      premium: true,
      expiresAtMs: now + day,
      productId: "monthly",
      lastEventMs: now - day,
      lastEventIds: ["e1"],
    };
    for (const old of [undefined, before]) {
      const { deps, stored } = fakeDeps([user("u1")], {
        stored: new Map(old ? [["u1", old]] : []),
      });
      deps.entitlements.userExists = async () => {
        throw new Error("auth down");
      };
      await assert.rejects(syncPremium(caller(), { uid: "u1" }, deps), {
        message: "auth down",
      });
      assert.equal(stored.has("u1"), old !== undefined);
    }
  });

  test("Auth failing after the write keeps what the webhook wrote since", async () => {
    const { deps, stored } = fakeDeps([user("u1")]);
    const bought: StoredEntitlement = {
      premium: true,
      expiresAtMs: now + 365 * day,
      productId: "yearly",
      readAtMs: now + 1000,
      lastEventMs: now + 500,
      lastEventIds: ["bought"],
    };
    deps.entitlements.userExists = async () => {
      assert.equal(stored.has("u1"), true);
      stored.set("u1", bought);
      throw new Error("auth down");
    };
    await assert.rejects(syncPremium(caller(), { uid: "u1" }, deps), {
      message: "auth down",
    });
    assert.deepEqual(stored.get("u1"), bought);
  });

  test("refuses an unknown user; RevenueCat failing writes nothing", async () => {
    const { deps, stored } = fakeDeps([user("u1")], {
      customer: async () => {
        throw new RevenueCatError("/customers/u1", 403, "{}");
      },
    });
    assert.equal(
      await reasonOf(syncPremium(caller(), { uid: "u2" }, deps)),
      Reason.userNotFound,
    );
    assert.equal(
      await reasonOf(syncPremium(caller(), { uid: "u1" }, deps)),
      Reason.revenueCatFailed,
    );
    assert.equal(stored.size, 0);
  });
});

describe("setAdmin", () => {
  test("sets or removes the claim", async () => {
    const { deps, changes } = fakeDeps([user("u1")]);
    await setAdmin(caller(), { uid: "u1", admin: true }, deps);
    await setAdmin(caller(), { uid: "u1", admin: false }, deps);
    assert.deepEqual(changes, ["admin u1 true", "admin u1 false"]);
  });

  test("refuses the caller's own account, a missing flag or user", async () => {
    const { deps, changes } = fakeDeps([user("u1"), user("admin1")]);
    assert.equal(
      await reasonOf(setAdmin(caller(), { uid: "admin1", admin: false }, deps)),
      Reason.ownAccount,
    );
    assert.equal(
      await reasonOf(setAdmin(caller(), { uid: "u1" }, deps)),
      Reason.invalidInput,
    );
    assert.equal(
      await reasonOf(setAdmin(caller(), { uid: "u2", admin: true }, deps)),
      Reason.userNotFound,
    );
    assert.deepEqual(changes, []);
  });
});

describe("deleteUser", () => {
  test("deletes as the app's own deletion does, the sign-in after the data", async () => {
    const { deps, changes } = fakeDeps([user("u1")]);
    await deleteUser(caller(), { uid: "u1" }, deps);
    assert.deepEqual(changes.slice(0, 4).sort(), [
      "documents u1",
      "entitlement u1",
      "files u1",
      "revenue u1",
    ]);
    assert.equal(changes[4], "auth u1");
  });

  test("refuses the caller's own account", async () => {
    const { deps, changes } = fakeDeps([user("admin1")]);
    assert.equal(
      await reasonOf(deleteUser(caller(), { uid: "admin1" }, deps)),
      Reason.ownAccount,
    );
    assert.deepEqual(changes, []);
  });
});
