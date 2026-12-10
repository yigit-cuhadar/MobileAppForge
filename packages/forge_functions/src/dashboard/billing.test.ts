import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { BILLING_EVENTS, BillingEvents, billingEventsOf } from "./billing";

const at = Date.UTC(2026, 10, 21);

describe("billingEventsOf", () => {
  test("lists the project's environments' latest problems, newest first", async () => {
    const events: BillingEvents = async () => [
      {
        atMillis: at,
        appUserId: "u1",
        productId: "monthly",
        environment: "PRODUCTION",
        billingProblem: "billing-issue",
      },
      {
        atMillis: at + 1,
        appUserId: null,
        productId: "yearly",
        environment: "PRODUCTION",
        billingProblem: "refund",
      },
      {
        atMillis: at + 2,
        appUserId: "u2",
        productId: "monthly",
        environment: "SANDBOX",
        billingProblem: "refund",
      },
    ];
    assert.deepEqual(await billingEventsOf(["PRODUCTION"], events), {
      events: [
        { atMillis: at + 1, uid: null, productId: "yearly", kind: "refund" },
        {
          atMillis: at,
          uid: "u1",
          productId: "monthly",
          kind: "billing-issue",
        },
      ],
    });
  });

  test("keeps at most the latest BILLING_EVENTS", async () => {
    const events: BillingEvents = async () =>
      Array.from({ length: BILLING_EVENTS + 5 }, (_, i) => ({
        atMillis: at + i,
        appUserId: "u1",
        productId: null,
        environment: "PRODUCTION",
        billingProblem: "refund" as const,
      }));
    const { events: listed } = await billingEventsOf(["PRODUCTION"], events);
    assert.equal(listed.length, BILLING_EVENTS);
    assert.equal(listed[0].atMillis, at + BILLING_EVENTS + 4);
  });
});
