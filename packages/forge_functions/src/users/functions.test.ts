import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { AdminUsersConfig, adminListUsersFunction } from "./functions";

const config: AdminUsersConfig = {
  region: "europe-west1",
  account: {
    userDocument: (uid) => `users/${uid}`,
    userFiles: (uid) => `users/${uid}`,
    entitlements: "entitlements",
    revenueEvents: "revenueEvents",
  },
  devices: (uid) => `users/${uid}/devices`,
  extras: () => ({ rows: async () => new Map(), detail: async () => ({}) }),
};

/** The secrets a deployed function needs. */
const secretsOf = (fn: unknown) =>
  (
    (fn as { __endpoint: { secretEnvironmentVariables?: { key: string }[] } })
      .__endpoint.secretEnvironmentVariables ?? []
  ).map((secret) => secret.key);

describe("usersCallable", () => {
  test("needs the RevenueCat key's secret with RevenueCat", () => {
    const revenueCat = {
      projectId: "proj1",
      entitlement: "premium",
      entitlementId: "entl1",
      apiKeySecret: "REVENUECAT_API_KEY",
    };
    assert.deepEqual(
      secretsOf(adminListUsersFunction({ ...config, revenueCat })),
      ["REVENUECAT_API_KEY"],
    );
  });

  test("needs no secret without RevenueCat", () => {
    assert.deepEqual(secretsOf(adminListUsersFunction(config)), []);
  });
});
