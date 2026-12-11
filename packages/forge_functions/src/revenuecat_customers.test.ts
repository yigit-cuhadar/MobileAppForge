import assert from "node:assert/strict";
import { describe, test } from "node:test";

import { projectUrl } from "./revenuecat";
import {
  RevenueCatError,
  parseCustomer,
  revenueCatGrants,
} from "./revenuecat_customers";

/** The documented customer shape, values changed. */
const customerBody = {
  object: "customer",
  id: "u1",
  last_seen_at: 1_700_000_000_000,
  last_seen_app_version: "1.0.0",
  last_seen_platform: "iOS",
  last_seen_platform_version: "18.1",
  active_entitlements: {
    object: "list",
    items: [
      { object: "customer.active_entitlement", entitlement_id: "entl_other", expires_at: 5 },
      { object: "customer.active_entitlement", entitlement_id: "entl_premium", expires_at: null },
    ],
  },
};

const subscriptionsBody = {
  object: "list",
  items: [
    {
      object: "subscription",
      store: "promotional",
      status: "active",
      gives_access: true,
      product_id: null,
      current_period_ends_at: 1_800_000_000_000,
      auto_renewal_status: "will_not_renew",
    },
  ],
};

const project = { projectId: "proj1", entitlementId: "entl_premium" };

describe("parseCustomer", () => {
  test("reads Premium and the subscriptions", () => {
    assert.deepEqual(
      parseCustomer(customerBody, subscriptionsBody, "entl_premium"),
      {
        premium: { expiresAtMillis: null },
        subscriptions: [
          {
            store: "promotional",
            status: "active",
            givesAccess: true,
            productId: null,
            periodEndsAtMillis: 1_800_000_000_000,
            autoRenewal: "will_not_renew",
          },
        ],
      },
    );
  });

  test("no premium entitlement and missing fields read as none", () => {
    const customer = parseCustomer({}, {}, "entl_premium");
    assert.equal(customer.premium, null);
    assert.deepEqual(customer.subscriptions, []);
  });
});

type Answer = [number, unknown];

/** [answers] in turn, one per request. */
const inTurn = (...answers: Answer[]) => () => answers.shift() ?? [500, {}];

/**
 * Answers each path with [routes]' status and body (404 for any other);
 * records requests.
 */
function fakeFetch(routes: Record<string, Answer | (() => Answer)>) {
  const requests: { path: string; method: string; body: unknown }[] = [];
  const fetcher = (async (url: string, init: RequestInit) => {
    const path = url.slice(projectUrl(project.projectId).length);
    requests.push({
      path,
      method: init.method ?? "GET",
      body: init.body ? JSON.parse(init.body as string) : undefined,
    });
    assert.equal(
      (init.headers as Record<string, string>).Authorization,
      "Bearer key",
    );
    const route = routes[path] ?? [404, {}];
    const [status, body] = typeof route === "function" ? route() : route;
    return new Response(JSON.stringify(body), { status });
  }) as typeof fetch;
  return { fetcher, requests };
}

describe("revenueCatGrants", () => {
  test("grants and revokes premium by its API v2 id", async () => {
    const { fetcher, requests } = fakeFetch({
      "/customers/u%2F1/actions/grant_entitlement": [201, customerBody],
      "/customers/u%2F1/actions/revoke_granted_entitlement": [200, customerBody],
    });
    const grants = revenueCatGrants(project, "key", fetcher);
    await grants.grant("u/1", 1234);
    await grants.revoke("u/1");
    assert.deepEqual(requests, [
      {
        path: "/customers/u%2F1/actions/grant_entitlement",
        method: "POST",
        body: { entitlement_id: "entl_premium", expires_at: 1234 },
      },
      {
        path: "/customers/u%2F1/actions/revoke_granted_entitlement",
        method: "POST",
        body: { entitlement_id: "entl_premium" },
      },
    ]);
  });

  test("reads a customer, or null when RevenueCat has none", async () => {
    const { fetcher } = fakeFetch({
      "/customers/u1": [200, customerBody],
      "/customers/u1/subscriptions": [200, subscriptionsBody],
    });
    const grants = revenueCatGrants(project, "key", fetcher);
    assert.deepEqual((await grants.customer("u1"))?.premium, {
      expiresAtMillis: null,
    });
    assert.equal(await grants.customer("u2"), null);
  });

  const grantPath = "/customers/u1/actions/grant_entitlement";
  const revokePath = "/customers/u1/actions/revoke_granted_entitlement";
  const notFound: Answer = [404, { object: "error", type: "resource_missing" }];

  test("grant makes the customer RevenueCat has never seen", async () => {
    const { fetcher, requests } = fakeFetch({
      [grantPath]: inTurn(notFound, [201, customerBody]),
      "/customers": [201, customerBody],
    });
    await revenueCatGrants(project, "key", fetcher).grant("u1", 1234);
    assert.deepEqual(
      requests.map((r) => [r.method, r.path, r.body]),
      [
        ["POST", grantPath, { entitlement_id: "entl_premium", expires_at: 1234 }],
        ["POST", "/customers", { id: "u1" }],
        ["POST", grantPath, { entitlement_id: "entl_premium", expires_at: 1234 }],
      ],
    );
  });

  test("grant takes a customer the app made meanwhile (409)", async () => {
    const { fetcher, requests } = fakeFetch({
      [grantPath]: inTurn(notFound, [201, customerBody]),
      "/customers": [409, { object: "error", type: "resource_already_exists" }],
    });
    await revenueCatGrants(project, "key", fetcher).grant("u1", 1234);
    assert.equal(requests.length, 3);
  });

  test("grant fails when the customer cannot be made", async () => {
    const { fetcher } = fakeFetch({
      [grantPath]: notFound,
      "/customers": [400, { type: "parameter_error" }],
    });
    await assert.rejects(
      revenueCatGrants(project, "key", fetcher).grant("u1", 1),
      (error: RevenueCatError) =>
        error.path === "/customers" && error.status === 400,
    );
  });

  test("revoke for a customer RevenueCat has never seen does nothing", async () => {
    const { fetcher, requests } = fakeFetch({ [revokePath]: notFound });
    await revenueCatGrants(project, "key", fetcher).revoke("u1");
    assert.deepEqual(
      requests.map((r) => [r.method, r.path]),
      [
        ["POST", revokePath],
        ["GET", "/customers/u1"],
      ],
    );
  });

  test("revoke's 404 for a known customer is a refusal", async () => {
    const { fetcher } = fakeFetch({
      [revokePath]: notFound,
      "/customers/u1": [200, customerBody],
    });
    await assert.rejects(
      revenueCatGrants(project, "key", fetcher).revoke("u1"),
      (error: RevenueCatError) =>
        error.status === 404 && error.body.includes("resource_missing"),
    );
  });

  test("a refusal throws with RevenueCat's status", async () => {
    const { fetcher } = fakeFetch({
      "/customers/u1/actions/grant_entitlement": [403, { type: "authorization_error" }],
    });
    await assert.rejects(
      revenueCatGrants(project, "key", fetcher).grant("u1", 1),
      (error: RevenueCatError) => error.status === 403,
    );
  });
});
