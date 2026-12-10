import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { BigQuery } from "@google-cloud/bigquery";
import { Firestore } from "firebase-admin/firestore";

import { PaywallTest } from "./report";
import {
  paywallParams,
  projectConfig,
  sql,
  warehouseSource,
} from "./warehouse";

describe("sql", () => {
  test("counts every funnel step under its field, in order", () => {
    const { funnel } = sql("p", "analytics_1", [
      { field: "onboardingComplete", event: "onboarding_complete" },
      { field: "paywallSeen", event: "paywall_view" },
    ]);
    const normalized = funnel.replace(/\s+/g, " ");
    assert.ok(normalized.includes("FROM `p.analytics_1.events_*`"));
    assert.ok(
      normalized.includes(
        "LOGICAL_OR(event_name = 'onboarding_complete') AS step_0, " +
          "LOGICAL_OR(event_name = 'paywall_view') AS step_1, ARRAY_AGG",
      ),
    );
    assert.ok(
      normalized.includes(
        "SELECT COUNT(*) AS installed, " +
          "COUNTIF(later.step_0) AS onboardingComplete, " +
          "COUNTIF(later.step_1) AS paywallSeen, " +
          "COUNTIF(later.uid IN UNNEST(@trialUids)) AS trialStarted",
      ),
    );
  });

  test("refuses a step name that is not a plain name", () => {
    for (const step of [
      { field: "a b", event: "e" },
      { field: "f", event: "e') OR (1=1" },
    ]) {
      assert.throws(() => sql("p", "a", [step]), JSON.stringify(step));
    }
  });
});

const paywallTest: PaywallTest = {
  viewEvent: "paywall_view",
  purchaseEvent: "paywall_purchase",
  armParam: "layout",
  planParam: "plan",
  arms: ["a", "b"],
  plans: ["yearly", "monthly"],
};

describe("sql.paywallArms", () => {
  test("counts views and purchases by arm, and purchases by plan", () => {
    const normalized = sql("p", "analytics_1", [])
      .paywallArms(2)
      .replace(/\s+/g, " ");
    assert.ok(normalized.includes("FROM `p.analytics_1.events_*`"));
    assert.ok(
      normalized.includes(
        "(SELECT value.string_value FROM UNNEST(event_params) WHERE key = @armParam) AS arm, " +
          "(SELECT value.string_value FROM UNNEST(event_params) WHERE key = @planParam) AS plan",
      ),
    );
    assert.ok(
      normalized.includes(
        "_TABLE_SUFFIX BETWEEN @from AND @to " +
          "AND event_name IN (@viewEvent, @purchaseEvent)",
      ),
    );
    assert.ok(
      normalized.includes(
        "SELECT arm, COUNTIF(event_name = @viewEvent) AS views, " +
          "COUNTIF(event_name = @purchaseEvent AND plan = @plans[OFFSET(0)]) AS plan_0, " +
          "COUNTIF(event_name = @purchaseEvent AND plan = @plans[OFFSET(1)]) AS plan_1, " +
          "COUNTIF(event_name = @purchaseEvent) AS purchases " +
          "FROM shown WHERE arm IN UNNEST(@arms) GROUP BY arm",
      ),
    );
  });

  test("takes every name as a parameter, the arrays as strings", () => {
    assert.deepEqual(paywallParams(paywallTest), {
      params: {
        viewEvent: "paywall_view",
        purchaseEvent: "paywall_purchase",
        armParam: "layout",
        planParam: "plan",
        arms: ["a", "b"],
        plans: ["yearly", "monthly"],
      },
      types: { arms: ["STRING"], plans: ["STRING"] },
    });
  });
});

describe("warehouseSource.paywallArms", () => {
  test("asks for the range's arms and reads the plan columns by code", async () => {
    const queries: Record<string, unknown>[] = [];
    const bigQuery = {
      async query(options: Record<string, unknown>) {
        queries.push(options);
        return [
          [{ arm: "a", views: 50, plan_0: 4, plan_1: 1, purchases: 6 }],
        ];
      },
    } as unknown as BigQuery;
    const source = warehouseSource(bigQuery, {} as Firestore, {
      projectId: "p",
      analytics: "analytics_1",
      location: "EU",
      crashlyticsTables: [],
      funnel: [],
      timeZone: "UTC",
      revenueEvents: "revenueEvents",
      revenueSnapshots: "dashboardRevenue",
    });

    const rows = await source.paywallArms(
      { from: "2026-11-14", to: "2026-11-20" },
      paywallTest,
    );

    assert.deepEqual(rows, [
      {
        arm: "a",
        views: 50,
        purchases: 6,
        plans: { yearly: 4, monthly: 1 },
      },
    ]);
    assert.equal(queries.length, 1);
    const [{ query, params, types, location }] = queries;
    assert.equal(query, sql("p", "analytics_1", []).paywallArms(2));
    assert.deepEqual(params, {
      from: "20261114",
      to: "20261120",
      ...paywallParams(paywallTest).params,
    });
    assert.deepEqual(types, { arms: ["STRING"], plans: ["STRING"] });
    assert.equal(location, "EU");
  });
});

describe("warehouseSource.revenueEvents", () => {
  test("is none without a collection of RevenueCat events", async () => {
    const source = warehouseSource({} as BigQuery, {} as Firestore, {
      projectId: "p",
      analytics: "analytics_1",
      location: "EU",
      crashlyticsTables: [],
      funnel: [],
      timeZone: "UTC",
      revenueSnapshots: "dashboardRevenue",
    });
    assert.deepEqual(await source.revenueEvents(), []);
  });
});

describe("projectConfig", () => {
  const projects = {
    "app-dev": { analytics: "analytics_1", environments: [], revenue: false },
  };

  test("is the named project's, with its id", () => {
    assert.deepEqual(projectConfig(projects, "app-dev"), {
      projectId: "app-dev",
      ...projects["app-dev"],
    });
  });

  test("refuses a project without one", () => {
    assert.throws(() => projectConfig(projects, "other"));
  });
});
