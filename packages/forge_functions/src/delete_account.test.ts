import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { logger } from "firebase-functions/v2";
import { HttpsError } from "firebase-functions/v2/https";

import { AppleError } from "./apple";
import {
  AccountStore,
  Reason,
  deleteAccountOf,
  deleteAllUserFiles,
  deleteUserFiles,
} from "./delete_account";

const now = 1_000_000;

/** Records the codes revoked at Apple; refuses when [error] is given. */
function fakeApple(error?: Error) {
  const revoked: string[] = [];
  const revoke = async (code: string) => {
    if (error) throw error;
    revoked.push(code);
  };
  return { revoke, revoked };
}

type Auth = Parameters<typeof deleteAccountOf>[0];

/** Deletes without an Apple code. */
const deleteOf = (auth: Auth, store: AccountStore, nowSeconds: number) =>
  deleteAccountOf(auth, undefined, store, fakeApple().revoke, nowSeconds);

const caller = (provider: string, authTime: number): Auth =>
  ({
    uid: "u1",
    token: { auth_time: authTime, firebase: { sign_in_provider: provider } },
    rawToken: "",
  }) as unknown as Auth;

/**
 * Records the steps; fails the steps named in [failing]. Auth has the user
 * until its step ran.
 */
function fakeStore(failing: string[] = []) {
  const done: string[] = [];
  const step = (name: string) => async (uid: string) => {
    if (failing.includes(name)) throw new Error(`${name} failed`);
    done.push(`${name} ${uid}`);
  };
  const store: AccountStore = {
    async userExists(uid) {
      if (failing.includes("lookup")) throw new Error("lookup failed");
      return !done.includes(`auth ${uid}`);
    },
    deleteUserDocuments: step("documents"),
    deleteEntitlement: step("entitlement"),
    unlinkRevenueEvents: step("revenue"),
    deleteFiles: step("files"),
    deleteAuthUser: step("auth"),
  };
  return { store, done };
}

describe("deleteAccountOf", () => {
  test("deletes documents, entitlement, files and revenue links, then the sign-in", async () => {
    const { store, done } = fakeStore();
    await deleteOf(caller("password", now - 10), store, now);
    assert.deepEqual(done.slice(0, 4).sort(), [
      "documents u1",
      "entitlement u1",
      "files u1",
      "revenue u1",
    ]);
    assert.equal(done[4], "auth u1");
  });

  test("clears the entitlement and revenue links again after the sign-in", async () => {
    // A webhook event that found the user before the sign-in went may have
    // written them again.
    const { store, done } = fakeStore();
    await deleteOf(caller("password", now), store, now);
    assert.deepEqual(done.slice(5).sort(), ["entitlement u1", "revenue u1"]);
  });

  test("data left at the end does not fail the deletion", async () => {
    const { store, done } = fakeStore();
    let calls = 0;
    store.deleteEntitlement = async (uid) => {
      if (++calls === 2) throw new Error("unavailable");
      done.push(`entitlement ${uid}`);
    };
    await deleteOf(caller("password", now), store, now);
    assert.equal(done[4], "auth u1");
    assert.equal(done.length, 6);
  });

  test("refuses a caller who is not signed in", async () => {
    const { store, done } = fakeStore();
    await assert.rejects(
      deleteOf(undefined, store, now),
      (error: HttpsError) => error.code === "unauthenticated",
    );
    assert.deepEqual(done, []);
  });

  test("asks for a recent sign-in and deletes nothing", async () => {
    const { store, done } = fakeStore();
    await assert.rejects(
      deleteOf(caller("password", now - 301), store, now),
      (error: HttpsError) =>
        error.code === "failed-precondition" &&
        (error.details as { reason: string }).reason === Reason.recentSignIn,
    );
    assert.deepEqual(done, []);
  });

  test("a guest is deleted whenever it signed in", async () => {
    const { store, done } = fakeStore();
    await deleteOf(caller("anonymous", 0), store, now);
    assert.equal(done.length, 7);
  });

  for (const left of ["documents", "revenue", "files"]) {
    test(`says so when the ${left} are left, keeping the sign-in for a retry`, async () => {
      const failing = [left];
      const { store, done } = fakeStore(failing);
      await assert.rejects(
        deleteOf(caller("password", now), store, now),
        (error: HttpsError) =>
          error.code === "internal" &&
          (error.details as { reason: string } | undefined)?.reason ===
            Reason.signInNotDeleted,
      );
      assert.ok(!done.includes("auth u1"));
      failing.pop();
      await deleteOf(caller("password", now), store, now);
      assert.ok(done.includes(`${left} u1`));
      assert.ok(done.includes("auth u1"));
    });
  }

  for (const first of ["lookup", "entitlement"]) {
    test(`says that nothing was deleted when the ${first} fails`, async () => {
      const { store, done } = fakeStore([first]);
      await assert.rejects(
        deleteOf(caller("password", now), store, now),
        (error: HttpsError) =>
          error.code === "internal" &&
          (error.details as { reason: string }).reason ===
            Reason.nothingDeleted,
      );
      assert.deepEqual(done, []);
    });
  }

  test("a user Auth no longer has is done, however old the sign-in", async () => {
    const { store, done } = fakeStore();
    await deleteOf(caller("password", now - 290), store, now);
    done.length = 0;
    store.userExists = async () => false;
    await deleteOf(caller("password", now - 290), store, now + 20);
    // What a late event may have written again goes too.
    assert.ok(done.includes("entitlement u1") && done.includes("revenue u1"));
  });

  test("answers a failure only once every other step has settled", async () => {
    const { store, done } = fakeStore(["files"]);
    store.deleteUserDocuments = async (uid) => {
      await new Promise((resolve) => setImmediate(resolve));
      done.push(`documents ${uid}`);
    };
    await assert.rejects(deleteOf(caller("password", now), store, now));
    assert.ok(done.includes("documents u1"));
  });

  test("says when only the sign-in is left, so the app retries", async () => {
    const { store, done } = fakeStore(["auth"]);
    await assert.rejects(
      deleteOf(caller("password", now), store, now),
      (error: HttpsError) =>
        error.code === "internal" &&
        (error.details as { reason: string }).reason ===
          Reason.signInNotDeleted,
    );
    assert.equal(done.length, 4);
  });
});

describe("deleteAccountOf with an Apple code", () => {
  test("revokes at Apple before deleting anything", async () => {
    const { store, done } = fakeStore();
    const apple = fakeApple();
    await deleteAccountOf(
      caller("apple.com", now),
      "code-1",
      store,
      async (code) => {
        assert.deepEqual(done, []);
        await apple.revoke(code);
      },
      now,
    );
    assert.deepEqual(apple.revoked, ["code-1"]);
    assert.equal(done.length, 7);
  });

  test("a refused revocation logs Apple's answer, deleting nothing", async (t) => {
    const logged = t.mock.method(logger, "error", () => {});
    const { store, done } = fakeStore();
    const apple = fakeApple(
      new AppleError("token", 400, '{"error":"invalid_grant"}'),
    );
    await assert.rejects(
      deleteAccountOf(
        caller("apple.com", now),
        "code-1",
        store,
        apple.revoke,
        now,
      ),
      (error: HttpsError) =>
        error.code === "failed-precondition" &&
        (error.details as { reason: string }).reason ===
          Reason.appleRevokeFailed &&
        (error.details as { invalidGrant: boolean }).invalidGrant,
    );
    assert.deepEqual(done, []);
    const [, fields] = logged.mock.calls[0].arguments;
    assert.deepEqual(fields, {
      uid: "u1",
      endpoint: "token",
      status: 400,
      body: '{"error":"invalid_grant"}',
    });
    assert.ok(!JSON.stringify(logged.mock.calls).includes("code-1"));
  });

  test("only the code itself refused reads as an invalid grant", async () => {
    for (const refusal of [
      new AppleError("token", 400, '{"error":"invalid_client"}'),
      new AppleError("token", 503, "<html>"),
      new AppleError("revoke", 400, '{"error":"invalid_grant"}'),
      new Error("fetch failed"),
    ]) {
      const { store, done } = fakeStore();
      await assert.rejects(
        deleteAccountOf(
          caller("apple.com", now),
          "code-1",
          store,
          fakeApple(refusal).revoke,
          now,
        ),
        (error: HttpsError) => {
          assert.deepEqual(error.details, {
            reason: Reason.appleRevokeFailed,
            invalidGrant: false,
          });
          return true;
        },
      );
      assert.deepEqual(done, []);
    }
  });

  test("called again with the spent code once done, it answers as done", async () => {
    const { store } = fakeStore();
    let spent = false;
    const revoke = async () => {
      if (spent) throw new AppleError("token", 400, '{"error":"invalid_grant"}');
      spent = true;
    };
    const again = () =>
      deleteAccountOf(caller("apple.com", now), "code-1", store, revoke, now);
    await again();
    await again();
  });

  test("an old sign-in is refused before asking Apple", async () => {
    const { store } = fakeStore();
    const apple = fakeApple();
    await assert.rejects(
      deleteAccountOf(
        caller("apple.com", now - 301),
        "code-1",
        store,
        apple.revoke,
        now,
      ),
      (error: HttpsError) =>
        (error.details as { reason: string }).reason === Reason.recentSignIn,
    );
    assert.deepEqual(apple.revoked, []);
  });

  test("without a code nothing is revoked", async () => {
    const { store, done } = fakeStore();
    const apple = fakeApple();
    await deleteAccountOf(
      caller("apple.com", now),
      undefined,
      store,
      apple.revoke,
      now,
    );
    assert.deepEqual(apple.revoked, []);
    assert.equal(done.length, 7);
  });

  test("a code that is not a string is refused, deleting nothing", async () => {
    const { store, done } = fakeStore();
    const apple = fakeApple();
    await assert.rejects(
      deleteAccountOf(caller("apple.com", now), 42, store, apple.revoke, now),
      (error: HttpsError) => error.code === "invalid-argument",
    );
    assert.deepEqual([...done, ...apple.revoked], []);
  });
});

describe("deleteUserFiles", () => {
  test("deletes the user's prefix only", async () => {
    const prefixes: string[] = [];
    await deleteUserFiles(
      () => ({
        deleteFiles: async ({ prefix }) => prefixes.push(prefix),
      }),
      "u1",
      "users/u1/",
    );
    assert.deepEqual(prefixes, ["users/u1/"]);
  });

  test("a missing default bucket is nothing to delete", async () => {
    await deleteUserFiles(
      () => ({
        deleteFiles: async () => {
          throw Object.assign(new Error("Not Found"), { code: 404 });
        },
      }),
      "u1",
      "users/u1/",
    );
    await deleteUserFiles(() => {
      throw new Error("Bucket name not specified or invalid.");
    }, "u1", "users/u1/");
  });

  test("files another run deleted meanwhile are no failure; the rest are tried", async () => {
    const gone = Object.assign(new Error("No such object"), { code: 404 });
    const forbidden = Object.assign(new Error("Forbidden"), { code: 403 });
    const failingWith = (errors: Error[]) => () => ({
      deleteFiles: async ({ force }: { force: boolean }) => {
        // Without `force` Storage stops at the first failure.
        throw force ? errors : errors[0];
      },
    });
    await deleteUserFiles(failingWith([gone, gone]), "u1", "users/u1/");
    await assert.rejects(
      deleteUserFiles(failingWith([gone, forbidden]), "u1", "users/u1/"),
      forbidden,
    );
  });

  test("other failures fail the deletion", async () => {
    await assert.rejects(
      deleteUserFiles(
        () => ({
          deleteFiles: async () => {
            throw Object.assign(new Error("Forbidden"), { code: 403 });
          },
        }),
        "u1",
        "users/u1/",
      ),
    );
  });
});

describe("deleteAllUserFiles", () => {
  const account = {
    userDocument: (uid: string) => `users/${uid}`,
    userFiles: (uid: string) => `users/${uid}/`,
    entitlements: "entitlements",
    revenueEvents: "revenueEvents",
  };

  /** Records "bucket prefix" per deletion; the default bucket is "-". */
  function fakeBuckets() {
    const deleted: string[] = [];
    const bucket = (name?: string) => ({
      deleteFiles: async ({ prefix }: { prefix: string }) =>
        deleted.push(`${name ?? "-"} ${prefix}`),
    });
    return { bucket, deleted };
  }

  test("without other buckets, deletes the default bucket's prefix", async () => {
    const { bucket, deleted } = fakeBuckets();
    await deleteAllUserFiles(bucket, account, "u1");
    assert.deepEqual(deleted, ["- users/u1/"]);
  });

  test("deletes the user's prefix in every other bucket too", async () => {
    const { bucket, deleted } = fakeBuckets();
    await deleteAllUserFiles(
      bucket,
      {
        ...account,
        otherFiles: (uid) => [{ bucket: "p-training", prefix: `training/${uid}/` }],
      },
      "u1",
    );
    assert.deepEqual(deleted.sort(), ["- users/u1/", "p-training training/u1/"]);
  });
});
