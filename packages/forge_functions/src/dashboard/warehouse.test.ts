import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { projectConfig, sql } from "./warehouse";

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
