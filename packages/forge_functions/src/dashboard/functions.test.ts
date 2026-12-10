import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
  dashboardNightlyFunction,
  dashboardRefreshFunction,
} from "./functions";
import { DashboardConfig } from "./run";

const config = {
  region: "europe-west1",
  timeZone: "UTC",
  schedule: "0 6 * * *",
  projects: {},
  location: "EU",
  crashlyticsTables: [],
  funnel: [],
  metrics: () => ({}),
  collections: { dashboard: "dashboard", revenueSnapshots: "dashboardRevenue" },
} as unknown as DashboardConfig;

const revenueCat = {
  projectId: "proj1",
  entitlement: "premium",
  entitlementId: "entl1",
  apiKeySecret: "REVENUECAT_API_KEY",
};

/** The secrets a deployed function needs. */
const secretsOf = (fn: unknown) =>
  (
    (fn as { __endpoint: { secretEnvironmentVariables?: { key: string }[] } })
      .__endpoint.secretEnvironmentVariables ?? []
  ).map((secret) => secret.key);

describe("dashboard functions", () => {
  test("need the RevenueCat key's secret with RevenueCat", () => {
    for (const factory of [
      dashboardNightlyFunction,
      dashboardRefreshFunction,
    ]) {
      assert.deepEqual(secretsOf(factory({ ...config, revenueCat })), [
        "REVENUECAT_API_KEY",
      ]);
    }
  });

  test("need no secret without RevenueCat", () => {
    for (const factory of [
      dashboardNightlyFunction,
      dashboardRefreshFunction,
    ]) {
      assert.deepEqual(secretsOf(factory(config)), []);
    }
  });
});
