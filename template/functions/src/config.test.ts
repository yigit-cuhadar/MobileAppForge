import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { REGION, deleteAccountConfig, guestCleanupConfig } from "./config";

// The values the app and its rules already depend on; a change here is a
// change of behaviour, not of configuration.
describe("config", () => {
  test("every function runs in the region the app calls", () => {
    assert.equal(REGION, "europe-west1");
    assert.equal(deleteAccountConfig.region, REGION);
    assert.equal(guestCleanupConfig.region, REGION);
  });

  test("deletion removes the user document the app writes, and its files", () => {
    const { account } = deleteAccountConfig;
    assert.equal(account.userDocument("u1"), "users/u1");
    assert.equal(account.userFiles("u1"), "users/u1/");
    assert.equal(guestCleanupConfig.account, account);
  });

  test("Apple revocation signs with the APPLE_SIGN_IN_KEY secret", () => {
    assert.equal(deleteAccountConfig.apple.keySecret, "APPLE_SIGN_IN_KEY");
  });

  test("guests are kept 90 days", () => {
    assert.equal(guestCleanupConfig.retentionDays, 90);
  });
});
