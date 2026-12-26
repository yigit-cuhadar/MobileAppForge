import assert from "node:assert/strict";
import { describe, test } from "node:test";

import {
  EntitlementStore,
  NEVER_EXPIRES_MS,
  Reason,
  RevenueEventRecord,
  StoredEntitlement,
  TEMPORARY_GRANT_MS,
  CustomerSource,
  WebhookRequest,
  customerPremium,
  isUid,
  parseEvent,
  planSync,
  planUpdate,
  revenueCatWebhookOf,
  sameSecret,
  targetUid,
} from "./revenuecat_webhook";
import { Customer, Subscription } from "./revenuecat_customers";
import { samples, webhookBody } from "./revenuecat_webhook.samples";

const secret = "Bearer s3cret-value";
const hour = 60 * 60 * 1000;
const day = 24 * hour;

type Event = Record<string, unknown>;

/** [base] with [changes]; undefined removes a field. */
const event = (base: Event, changes: Event = {}): Event =>
  Object.fromEntries(
    Object.entries({ ...base, ...changes }).filter(([, v]) => v !== undefined),
  );

const post = (
  payload: unknown,
  overrides: Partial<WebhookRequest> = {},
): WebhookRequest => ({
  method: "POST",
  isJson: true,
  authorization: secret,
  body: payload,
  ...overrides,
});

/**
 * `entitlements` and Auth in memory. [options.failing] names a step that
 * throws; [options.duringApply] runs inside the transaction (e.g. an
 * account deleted meanwhile).
 */
function fakeStore(
  options: {
    users?: string[];
    failing?: "userExists" | "apply" | "record";
    duringApply?: (users: Set<string>) => void;
  } = {},
) {
  const users = new Set(options.users ?? ["u1", "u2", "u3"]);
  const docs = new Map<string, StoredEntitlement>();
  const deleted: string[] = [];
  const records = new Map<string, RevenueEventRecord>();
  const store: EntitlementStore = {
    async userExists(uid) {
      if (options.failing === "userExists") throw new Error("auth down");
      return users.has(uid);
    },
    async apply(uids, decide) {
      if (options.failing === "apply") throw new Error("aborted");
      const plan = decide(new Map(uids.map((uid) => [uid, docs.get(uid)])));
      options.duringApply?.(users);
      for (const [uid, entitlement] of plan.writes) docs.set(uid, entitlement);
      return plan;
    },
    async delete(uid) {
      deleted.push(uid);
      docs.delete(uid);
    },
    async deleteIfStill() {
      assert.fail("the panel's, not the webhook's");
    },
    async record(id, record) {
      if (options.failing === "record") throw new Error("write failed");
      records.set(id, record);
    },
  };
  return { store, docs, users, deleted, records };
}

type Fake = ReturnType<typeof fakeStore>;

const deliver = (fake: Fake, request: WebhookRequest) =>
  revenueCatWebhookOf(request, {
    authorization: secret,
    entitlement: "premium",
    store: fake.store,
  });

/** Delivers [payload] as an event and expects 200 with [reason]. */
async function expect200(fake: Fake, payload: Event, reason: string) {
  const response = await deliver(fake, post(webhookBody(payload)));
  assert.deepEqual(response, { status: 200, body: { reason } });
}

const doc = (fake: Fake, uid = "u1") => fake.docs.get(uid);

describe("authorization and request", () => {
  test("a wrong, missing or empty header is refused and nothing is read", async () => {
    const fake = fakeStore({ failing: "userExists" });
    const body = webhookBody(samples.INITIAL_PURCHASE);
    for (const authorization of [undefined, "", "Bearer wrong", `${secret} `]) {
      const response = await deliver(fake, post(body, { authorization }));
      assert.deepEqual(response, {
        status: 401,
        body: { reason: Reason.unauthorized },
      });
    }
    assert.equal(fake.docs.size, 0);
  });

  test("an unset secret refuses everything", async () => {
    const fake = fakeStore();
    const response = await revenueCatWebhookOf(
      post(webhookBody(samples.INITIAL_PURCHASE), { authorization: "" }),
      { authorization: "", entitlement: "premium", store: fake.store },
    );
    assert.equal(response.status, 401);
  });

  test("sameSecret compares the whole value", () => {
    assert.ok(sameSecret(secret, secret));
    assert.ok(!sameSecret("Bearer s3cret", secret));
    assert.ok(!sameSecret(undefined, secret));
  });

  test("only POST with JSON", async () => {
    const fake = fakeStore();
    const body = webhookBody(samples.INITIAL_PURCHASE);
    const get = await deliver(fake, post(body, { method: "GET" }));
    assert.equal(get.status, 405);
    const text = await deliver(fake, post(body, { isJson: false }));
    assert.equal(text.status, 415);
    assert.equal(fake.docs.size, 0);
  });

  test("a handled event that is malformed is a 400", async () => {
    const fake = fakeStore();
    const base = samples.INITIAL_PURCHASE;
    for (const payload of [
      null,
      {},
      { event: null },
      webhookBody(event(base, { type: undefined })),
      webhookBody(event(base, { id: 7 })),
      webhookBody(event(base, { event_timestamp_ms: "now" })),
      webhookBody(event(base, { expiration_at_ms: -1 })),
      webhookBody(event(base, { expiration_at_ms: 1e20 })),
    ]) {
      const response = await deliver(fake, post(payload));
      assert.deepEqual(response, {
        status: 400,
        body: { reason: Reason.invalidEvent },
      });
    }
  });

  test("TEST and unhandled types answer 200 whatever their shape", async () => {
    const fake = fakeStore({ failing: "userExists" });
    // The docs give TEST no sample, only "a purchase-like payload".
    await expect200(
      fake,
      event(samples.INITIAL_PURCHASE, { type: "TEST" }),
      Reason.testEvent,
    );
    for (const type of ["SUBSCRIBER_ALIAS", "INVOICE_ISSUANCE", "NEW_TYPE"]) {
      await expect200(
        fake,
        { type, id: 1, expiration_at_ms: "soon" },
        Reason.unhandledType,
      );
    }
    assert.equal(fake.docs.size, 0);
  });
});

describe("event types", () => {
  for (const name of [
    "INITIAL_PURCHASE",
    "RENEWAL",
    "UNCANCELLATION",
    "SUBSCRIPTION_PAUSED",
    "SUBSCRIPTION_EXTENDED",
    "REFUND_REVERSED",
  ] as const) {
    test(`${name} grants premium until its expiry, with its product`, async () => {
      const fake = fakeStore();
      const sample = samples[name];
      await expect200(fake, sample, Reason.applied);
      assert.deepEqual(doc(fake), {
        premium: true,
        expiresAtMs: sample.expiration_at_ms,
        productId: sample.product_id,
        lastEventMs: sample.event_timestamp_ms,
        lastEventIds: [sample.id],
      });
    });
  }

  test("CANCELLATION (unsubscribed) keeps premium to the end of the period", async () => {
    // The sample's app_user_id is anonymous; its alias is the uid.
    const fake = fakeStore();
    const sample = samples.CANCELLATION;
    await expect200(fake, sample, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, sample.expiration_at_ms);
  });

  test("CANCELLATION never shortens premium already known", async () => {
    const fake = fakeStore();
    const sample = samples.CANCELLATION;
    const later = sample.expiration_at_ms + 30 * day;
    await expect200(
      fake,
      event(samples.RENEWAL, {
        product_id: sample.product_id,
        expiration_at_ms: later,
        event_timestamp_ms: sample.event_timestamp_ms - hour,
      }),
      Reason.applied,
    );
    await expect200(fake, sample, Reason.applied);
    assert.equal(doc(fake)?.expiresAtMs, later);
  });

  test("a refund (CUSTOMER_SUPPORT) ends premium at once", async () => {
    const fake = fakeStore();
    const refund = samples.REFUND;
    await expect200(
      fake,
      event(samples.RENEWAL, {
        product_id: refund.product_id,
        expiration_at_ms: refund.event_timestamp_ms + 20 * day,
        event_timestamp_ms: refund.event_timestamp_ms - day,
      }),
      Reason.applied,
    );
    await expect200(fake, refund, Reason.applied);
    assert.equal(doc(fake)?.premium, false);
    assert.equal(doc(fake)?.expiresAtMs, refund.expiration_at_ms);
  });

  test("a refund of another product keeps the premium still running", async () => {
    const fake = fakeStore();
    const refund = samples.REFUND;
    const until = refund.event_timestamp_ms + 300 * day;
    await expect200(
      fake,
      event(samples.RENEWAL, {
        product_id: "com.revenuecat.myapp.yearly",
        expiration_at_ms: until,
        event_timestamp_ms: refund.event_timestamp_ms - day,
      }),
      Reason.applied,
    );
    await expect200(fake, refund, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, until);
  });

  test("EXPIRATION ends premium", async () => {
    const fake = fakeStore();
    const expiration = samples.EXPIRATION;
    await expect200(
      fake,
      event(samples.SUBSCRIPTION_EXTENDED, {
        event_timestamp_ms: expiration.event_timestamp_ms - 7 * day,
      }),
      Reason.applied,
    );
    await expect200(
      fake,
      event(expiration, { id: "expiration" }),
      Reason.applied,
    );
    assert.deepEqual(doc(fake), {
      premium: false,
      expiresAtMs: expiration.expiration_at_ms,
      productId: expiration.product_id,
      lastEventMs: expiration.event_timestamp_ms,
      lastEventIds: ["expiration"],
    });
  });

  test("EXPIRATION of another product keeps premium still running", async () => {
    // A plan switch: the old weekly product expires, the yearly runs on.
    const fake = fakeStore();
    const expiration = samples.EXPIRATION;
    const until = expiration.event_timestamp_ms + 300 * day;
    await expect200(
      fake,
      event(samples.RENEWAL, {
        product_id: "com.subscription.yearly",
        expiration_at_ms: until,
        event_timestamp_ms: expiration.event_timestamp_ms - day,
      }),
      Reason.applied,
    );
    await expect200(fake, expiration, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, until);
    assert.equal(doc(fake)?.productId, "com.subscription.yearly");
  });

  test("BILLING_ISSUE keeps premium through the grace period", async () => {
    const fake = fakeStore();
    const sample = samples.BILLING_ISSUE;
    await expect200(fake, sample, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, sample.grace_period_expiration_at_ms);
  });

  describe("BILLING_ISSUE and the billing error's CANCELLATION", () => {
    // No sample of a BILLING_ERROR cancellation exists: the CANCELLATION
    // sample with that documented reason, for the BILLING_ISSUE's period.
    const issue = samples.BILLING_ISSUE;
    const cancellation = event(samples.CANCELLATION, {
      cancel_reason: "BILLING_ERROR",
      product_id: issue.product_id,
      expiration_at_ms: issue.expiration_at_ms,
      event_timestamp_ms: issue.event_timestamp_ms + hour,
    });
    for (const [label, order] of [
      ["issue first", [issue, cancellation]],
      ["cancellation first", [cancellation, issue]],
    ] as const) {
      test(`keep premium until the grace period ends (${label})`, async () => {
        const fake = fakeStore();
        for (const payload of order) {
          await deliver(fake, post(webhookBody(payload)));
        }
        assert.equal(doc(fake)?.premium, true);
        assert.equal(
          doc(fake)?.expiresAtMs,
          issue.grace_period_expiration_at_ms,
        );
        assert.equal(doc(fake)?.lastEventMs, issue.event_timestamp_ms + hour);
      });
    }
  });

  test("PRODUCT_CHANGE stores the new product and never shortens", async () => {
    const fake = fakeStore();
    const change = samples.PRODUCT_CHANGE;
    const until = change.event_timestamp_ms + 20 * day;
    await expect200(
      fake,
      event(samples.RENEWAL, {
        product_id: change.product_id,
        expiration_at_ms: until,
        event_timestamp_ms: change.event_timestamp_ms - day,
      }),
      Reason.applied,
    );
    await expect200(fake, change, Reason.applied);
    assert.equal(doc(fake)?.productId, change.new_product_id);
    assert.equal(doc(fake)?.expiresAtMs, until);
  });

  test("NON_RENEWING_PURCHASE without an expiry never expires", async () => {
    const fake = fakeStore();
    await expect200(fake, samples.NON_RENEWING_PURCHASE, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, NEVER_EXPIRES_MS);
  });

  test("a refunded lifetime purchase loses premium", async () => {
    const fake = fakeStore();
    const purchase = samples.NON_RENEWING_PURCHASE;
    await expect200(fake, purchase, Reason.applied);
    await expect200(
      fake,
      event(samples.REFUND, {
        ...purchase,
        id: "refund",
        type: "CANCELLATION",
        cancel_reason: "CUSTOMER_SUPPORT",
        event_timestamp_ms: purchase.event_timestamp_ms + day,
      }),
      Reason.applied,
    );
    assert.equal(doc(fake)?.premium, false);
    assert.equal(doc(fake)?.expiresAtMs, purchase.event_timestamp_ms + day);
  });

  test("another type without an expiry is never lifetime", async () => {
    const fake = fakeStore();
    const renewal = event(samples.RENEWAL, { expiration_at_ms: null });
    await expect200(fake, renewal, Reason.noExpiry);
    assert.equal(fake.docs.size, 0);
    const known = samples.INITIAL_PURCHASE;
    await expect200(fake, known, Reason.applied);
    await expect200(
      fake,
      event(renewal, {
        id: "r2",
        event_timestamp_ms: known.event_timestamp_ms + 1,
      }),
      Reason.applied,
    );
    assert.equal(doc(fake)?.expiresAtMs, known.expiration_at_ms);
  });

  describe("TEMPORARY_ENTITLEMENT_GRANT", () => {
    const grant = samples.TEMPORARY_ENTITLEMENT_GRANT;

    test("grants premium for 24 hours from the event", async () => {
      const fake = fakeStore();
      await expect200(fake, grant, Reason.applied);
      assert.deepEqual(doc(fake), {
        premium: true,
        expiresAtMs: grant.event_timestamp_ms + TEMPORARY_GRANT_MS,
        lastEventMs: grant.event_timestamp_ms,
        lastEventIds: [grant.id],
      });
    });

    test("never shortens a later expiry", async () => {
      const fake = fakeStore();
      const until = grant.event_timestamp_ms + 30 * day;
      await expect200(
        fake,
        event(samples.RENEWAL, {
          expiration_at_ms: until,
          event_timestamp_ms: grant.event_timestamp_ms - day,
        }),
        Reason.applied,
      );
      await expect200(fake, grant, Reason.applied);
      assert.equal(doc(fake)?.expiresAtMs, until);
      assert.equal(doc(fake)?.productId, samples.RENEWAL.product_id);
    });

    test("an EXPIRATION after it ends premium", async () => {
      const fake = fakeStore();
      await expect200(fake, grant, Reason.applied);
      await expect200(
        fake,
        event(samples.EXPIRATION, {
          event_timestamp_ms: grant.event_timestamp_ms + hour,
          expiration_at_ms: grant.event_timestamp_ms + hour,
        }),
        Reason.applied,
      );
      assert.equal(doc(fake)?.premium, false);
    });
  });

  test("a product without the premium entitlement writes nothing", async () => {
    const fake = fakeStore();
    const sample = samples.INITIAL_PURCHASE;
    for (const ids of [null, ["pro"]]) {
      await expect200(
        fake,
        event(sample, { entitlement_ids: ids }),
        Reason.notPremium,
      );
    }
    await expect200(
      fake,
      event(samples.EXPIRATION, { entitlement_ids: ["pro"] }),
      Reason.notPremium,
    );
    assert.equal(fake.docs.size, 0);
  });

  test("sandbox purchases are applied like production ones", async () => {
    const fake = fakeStore();
    await expect200(
      fake,
      event(samples.INITIAL_PURCHASE, { environment: "SANDBOX" }),
      Reason.applied,
    );
    assert.equal(doc(fake)?.premium, true);
  });
});

describe("ordering and redelivery", () => {
  test("an older revocation or grant cannot undo a newer state", async () => {
    const fake = fakeStore();
    const expiration = samples.EXPIRATION;
    await expect200(fake, expiration, Reason.applied);
    await expect200(
      fake,
      event(samples.RENEWAL, {
        id: "late",
        event_timestamp_ms: expiration.event_timestamp_ms - day,
        expiration_at_ms: expiration.event_timestamp_ms + 6 * day,
      }),
      Reason.stale,
    );
    assert.equal(doc(fake)?.premium, false);
  });

  test("the same event delivered again is applied once", async () => {
    const fake = fakeStore();
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.applied);
    const first = doc(fake);
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.duplicate);
    assert.equal(doc(fake), first);
  });

  test("a redelivery after another event of its millisecond is still a no-op", async () => {
    const fake = fakeStore();
    const purchase = samples.INITIAL_PURCHASE;
    const twin = event(samples.EXPIRATION, {
      id: "twin",
      product_id: purchase.product_id,
      event_timestamp_ms: purchase.event_timestamp_ms,
    });
    await expect200(fake, purchase, Reason.applied);
    await expect200(fake, twin, Reason.applied);
    await expect200(fake, purchase, Reason.duplicate);
    await expect200(fake, twin, Reason.duplicate);
    assert.deepEqual(doc(fake)?.lastEventIds, [purchase.id, "twin"]);
  });

  describe("events of one millisecond end the same in either order", () => {
    const purchase = samples.INITIAL_PURCHASE;
    const at = purchase.event_timestamp_ms;
    const pairs: [string, Event, Event][] = [
      [
        "a purchase and an expiry",
        purchase,
        event(samples.EXPIRATION, {
          id: "expiry",
          product_id: purchase.product_id,
          event_timestamp_ms: at,
          expiration_at_ms: at,
        }),
      ],
      [
        "two products",
        purchase,
        event(purchase, {
          id: "other",
          product_id: "com.subscription.yearly",
          expiration_at_ms: purchase.expiration_at_ms,
        }),
      ],
    ];
    for (const [label, a, b] of pairs) {
      test(label, async () => {
        const ab = fakeStore();
        await expect200(ab, a, Reason.applied);
        await expect200(ab, b, Reason.applied);
        const ba = fakeStore();
        await expect200(ba, b, Reason.applied);
        await expect200(ba, a, Reason.applied);
        const [docAb, docBa] = [doc(ab), doc(ba)];
        assert.ok(docAb && docBa);
        const { lastEventIds: idsAb, ...stateAb } = docAb;
        const { lastEventIds: idsBa, ...stateBa } = docBa;
        assert.deepEqual(stateAb, stateBa);
        assert.deepEqual([...idsAb].sort(), [...idsBa].sort());
        assert.equal(stateAb.premium, true);
      });
    }
  });
});

describe("users", () => {
  test("anonymous RevenueCat ids are never written", async () => {
    const fake = fakeStore();
    await expect200(
      fake,
      event(samples.CANCELLATION, {
        aliases: [samples.CANCELLATION.original_app_user_id],
      }),
      Reason.noUser,
    );
    assert.equal(fake.docs.size, 0);
  });

  test("targetUid refuses to pick between two uids", () => {
    const parsed = parseEvent(
      webhookBody(
        event(samples.CANCELLATION, {
          aliases: ["u1", "u2"],
        }),
      ),
    );
    assert.ok(parsed);
    assert.equal(targetUid(parsed), undefined);
  });

  test("isUid refuses ids that cannot be a document id", () => {
    assert.ok(isUid("abcDEF123"));
    for (const id of ["", "a/b", "x".repeat(129), "$RCAnonymousID:1"]) {
      assert.ok(!isUid(id), id);
    }
  });

  test("a deleted account is not written, and what was left is deleted", async () => {
    const fake = fakeStore({ users: ["u2"] });
    // Left by an earlier delivery that failed after writing.
    fake.docs.set("u1", {
      premium: true,
      expiresAtMs: 1,
      lastEventMs: 0,
      lastEventIds: [],
    });
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.deletedUser);
    assert.equal(fake.docs.size, 0);
    assert.deepEqual(fake.deleted, ["u1"]);
  });

  test("an account deleted while the event was written is cleaned up", async () => {
    const fake = fakeStore({ duringApply: (users) => users.delete("u1") });
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.applied);
    assert.equal(fake.docs.size, 0);
  });
});

describe("TRANSFER", () => {
  const transfer = samples.TRANSFER;
  const purchase = samples.INITIAL_PURCHASE;

  test("moves premium from the old uid to the new one", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    await expect200(fake, transfer, Reason.applied);
    assert.deepEqual(doc(fake, "u1"), {
      premium: false,
      expiresAtMs: purchase.expiration_at_ms,
      productId: purchase.product_id,
      lastEventMs: transfer.event_timestamp_ms,
      lastEventIds: [transfer.id],
    });
    assert.deepEqual(doc(fake, "u2"), {
      premium: true,
      expiresAtMs: purchase.expiration_at_ms,
      productId: purchase.product_id,
      lastEventMs: transfer.event_timestamp_ms,
      lastEventIds: [transfer.id],
    });
  });

  test("an older event for the old uid cannot grant it again", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    await expect200(fake, transfer, Reason.applied);
    await expect200(fake, event(samples.RENEWAL, { id: "late" }), Reason.stale);
    assert.equal(doc(fake, "u1")?.premium, false);
  });

  test("keeps a later expiry the new uid already has", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    const later = purchase.expiration_at_ms + 90 * day;
    await expect200(
      fake,
      event(purchase, {
        id: "u2-purchase",
        app_user_id: "u2",
        expiration_at_ms: later,
      }),
      Reason.applied,
    );
    await expect200(fake, transfer, Reason.applied);
    assert.equal(doc(fake, "u2")?.expiresAtMs, later);
  });

  test("from an anonymous id there is nothing known to move", async () => {
    const fake = fakeStore();
    await expect200(
      fake,
      event(transfer, { transferred_from: ["$RCAnonymousID:1"] }),
      Reason.nothingToTransfer,
    );
    assert.equal(fake.docs.size, 0);
  });

  test("only anonymous ids, or only deleted accounts, write nothing", async () => {
    const fake = fakeStore({ users: [] });
    await expect200(
      fake,
      event(transfer, {
        transferred_from: ["$RCAnonymousID:1"],
        transferred_to: [],
      }),
      Reason.noUser,
    );
    await expect200(fake, transfer, Reason.deletedUser);
    assert.deepEqual(fake.deleted.sort(), ["u1", "u2"]);
  });

  test("a deleted new owner gets nothing; the old one still loses it", async () => {
    const fake = fakeStore({ users: ["u1"] });
    await expect200(fake, purchase, Reason.applied);
    await expect200(
      fake,
      event(transfer, { transferred_to: ["u9"] }),
      Reason.applied,
    );
    assert.equal(doc(fake, "u1")?.premium, false);
    assert.ok(!fake.docs.has("u9"));
    assert.ok(fake.deleted.includes("u9"));
  });

  test("redelivered, it changes nothing", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    await expect200(fake, transfer, Reason.applied);
    await expect200(fake, transfer, Reason.duplicate);
  });

  test("without RevenueCat, nothing known for the old owner moves nothing", async () => {
    const fake = fakeStore({ users: ["u2"] });
    await expect200(fake, transfer, Reason.nothingToTransfer);
    assert.equal(fake.docs.size, 0);
  });
});

/** When the tests read RevenueCat's customers: after the samples' events. */
const readAt = Date.UTC(2026, 0, 1);

/** A store subscription, as RevenueCat's API lists it. */
const subscription = (
  productId: string,
  periodEndsAtMillis: number,
  changes: Partial<Subscription> = {},
): Subscription => ({
  store: "app_store",
  status: "active",
  givesAccess: true,
  productId,
  periodEndsAtMillis,
  autoRenewal: "will_renew",
  ...changes,
});

const promotionalGrant = (periodEndsAtMillis: number): Subscription => ({
  store: "promotional",
  status: "active",
  givesAccess: true,
  productId: null,
  periodEndsAtMillis,
  autoRenewal: "will_not_renew",
});

/**
 * A promotional grant's events, built on the docs' samples: RevenueCat
 * sends NON_RENEWING_PURCHASE, CANCELLATION and EXPIRATION for the
 * PROMOTIONAL store. The product id is made up.
 */
const promo = {
  store: "PROMOTIONAL",
  product_id: "rc_promo_premium_monthly",
  app_id: undefined,
};

describe("a promotional grant next to a store subscription", () => {
  const purchase = samples.INITIAL_PURCHASE;
  const subscriptionEnds = purchase.expiration_at_ms;
  const grantedAt = purchase.event_timestamp_ms + hour;
  const grant = event(samples.NON_RENEWING_PURCHASE, {
    ...promo,
    id: "promo-grant",
    event_timestamp_ms: grantedAt,
    expiration_at_ms: grantedAt + 3 * day,
  });
  const promoExpiration = event(samples.EXPIRATION, {
    ...promo,
    id: "promo-expiration",
    event_timestamp_ms: grantedAt + 3 * day + 1000,
    expiration_at_ms: grantedAt + 3 * day,
  });

  test("from the payload: the grant keeps the store product, its end keeps Premium", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    await expect200(fake, grant, Reason.applied);
    assert.equal(doc(fake)?.productId, purchase.product_id);
    await expect200(fake, promoExpiration, Reason.applied);
    assert.deepEqual(doc(fake), {
      premium: true,
      expiresAtMs: subscriptionEnds,
      productId: purchase.product_id,
      lastEventMs: promoExpiration.event_timestamp_ms,
      lastEventIds: [promoExpiration.id],
    });
  });

  test("from the payload: a revoked grant longer than the subscription keeps Premium", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    const long = event(grant, { expiration_at_ms: subscriptionEnds + 30 * day });
    await expect200(fake, long, Reason.applied);
    await expect200(
      fake,
      event(samples.CANCELLATION, {
        ...promo,
        id: "promo-revoke",
        event_timestamp_ms: grantedAt + day,
        cancel_reason: "DEVELOPER_INITIATED",
      }),
      Reason.applied,
    );
    await expect200(
      fake,
      event(promoExpiration, { event_timestamp_ms: grantedAt + day + 1 }),
      Reason.applied,
    );
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.productId, purchase.product_id);
  });

  test("from the payload: a grant alone ends with its expiration", async () => {
    const fake = fakeStore();
    await expect200(fake, grant, Reason.applied);
    assert.equal(doc(fake)?.productId, undefined);
    await expect200(fake, promoExpiration, Reason.applied);
    assert.equal(doc(fake)?.premium, false);
  });

  test("from RevenueCat: the grant's end leaves the subscription's Premium", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now: readAt });
    const fake = fakeStore();
    const revenueCat = customersOf({
      u1: {
        premium: { expiresAtMillis: subscriptionEnds },
        subscriptions: [
          subscription(purchase.product_id, subscriptionEnds),
          promotionalGrant(grantedAt + 3 * day),
        ],
      },
    });
    await expect200With(fake, revenueCat, promoExpiration, Reason.applied);
    assert.deepEqual(doc(fake), {
      premium: true,
      expiresAtMs: subscriptionEnds,
      productId: purchase.product_id,
      readAtMs: readAt,
      lastEventMs: promoExpiration.event_timestamp_ms,
      lastEventIds: [promoExpiration.id],
    });
  });
});

/** RevenueCat's customers by uid; unknown uids are none. Records reads. */
const customersOf = (
  customers: Record<string, Customer>,
): CustomerSource & { asked: string[] } => {
  const asked: string[] = [];
  return {
    asked,
    async customer(uid) {
      asked.push(uid);
      return customers[uid] ?? null;
    },
  };
};

const failingCustomers: CustomerSource = {
  async customer() {
    throw new Error("down");
  },
};

const deliverWith = (fake: Fake, revenueCat: CustomerSource, payload: Event) =>
  revenueCatWebhookOf(post(webhookBody(payload)), {
    authorization: secret,
    entitlement: "premium",
    store: fake.store,
    revenueCat,
  });

async function expect200With(
  fake: Fake,
  revenueCat: CustomerSource,
  payload: Event,
  reason: string,
) {
  const response = await deliverWith(fake, revenueCat, payload);
  assert.deepEqual(response, { status: 200, body: { reason } });
}

/** Delivers [payload] while RevenueCat cannot be read: a retry is asked. */
async function expectRetry(fake: Fake, payload: Event) {
  const response = await deliverWith(fake, failingCustomers, payload);
  assert.deepEqual(response, { status: 500, body: { reason: Reason.retry } });
}

describe("with RevenueCat's customer", () => {
  const purchase = samples.INITIAL_PURCHASE;
  const until = purchase.expiration_at_ms + 30 * day;
  const premiumCustomer: Customer = {
    premium: { expiresAtMillis: until },
    subscriptions: [subscription("com.subscription.yearly", until)],
  };

  test("the record is the customer's, not the payload's", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now: readAt });
    const fake = fakeStore();
    const revenueCat = customersOf({ u1: premiumCustomer });
    await expect200With(fake, revenueCat, purchase, Reason.applied);
    assert.deepEqual(revenueCat.asked, ["u1"]);
    assert.deepEqual(doc(fake), {
      premium: true,
      expiresAtMs: until,
      productId: "com.subscription.yearly",
      readAtMs: readAt,
      lastEventMs: purchase.event_timestamp_ms,
      lastEventIds: [purchase.id],
    });
  });

  test("a late event still writes the customer's state, keeping the latest event", async (t) => {
    t.mock.timers.enable({ apis: ["Date"], now: readAt });
    const fake = fakeStore();
    const revenueCat = customersOf({ u1: premiumCustomer });
    await expect200With(fake, revenueCat, samples.RENEWAL, Reason.applied);
    const late = event(purchase, {
      event_timestamp_ms: samples.RENEWAL.event_timestamp_ms - day,
    });
    await expect200With(fake, customersOf({}), late, Reason.applied);
    assert.deepEqual(doc(fake), {
      premium: false,
      expiresAtMs: late.event_timestamp_ms,
      readAtMs: readAt,
      lastEventMs: samples.RENEWAL.event_timestamp_ms,
      lastEventIds: [samples.RENEWAL.id],
    });
  });

  test("a read begun before the one stored changes nothing but the event order", async (t) => {
    const start = readAt;
    t.mock.timers.enable({ apis: ["Date"], now: start });
    const fake = fakeStore();
    const before = event(purchase, {
      id: "before",
      type: "EXPIRATION",
      event_timestamp_ms: start - 1000,
    });
    const bought = event(purchase, {
      id: "bought",
      event_timestamp_ms: start + 1000,
    });
    // A reads the customer before the purchase; B reads and writes after
    // it, while A's answer is on its way.
    const slow: CustomerSource = {
      async customer() {
        t.mock.timers.setTime(start + 2000);
        const fresh = customersOf({ u1: premiumCustomer });
        await expect200With(fake, fresh, bought, Reason.applied);
        return null;
      },
    };
    await expect200With(fake, slow, before, Reason.applied);
    assert.deepEqual(doc(fake), {
      premium: true,
      expiresAtMs: until,
      productId: "com.subscription.yearly",
      readAtMs: start + 2000,
      lastEventMs: start + 1000,
      lastEventIds: ["bought"],
    });
  });

  test("a read begun before an event applied from its payload does not undo it", async (t) => {
    const start = readAt;
    t.mock.timers.enable({ apis: ["Date"], now: start });
    const fake = fakeStore();
    const bought = event(purchase, {
      id: "bought",
      event_timestamp_ms: start + 1000,
      expiration_at_ms: start + 30 * day,
    });
    const slow: CustomerSource = {
      async customer() {
        t.mock.timers.setTime(start + 2000);
        await expectRetry(fake, bought);
        return null;
      },
    };
    await expect200With(
      fake,
      slow,
      event(purchase, { id: "before", event_timestamp_ms: start - 1000 }),
      Reason.applied,
    );
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, start + 30 * day);
  });

  test("no Premium and no record writes nothing", async () => {
    const fake = fakeStore();
    await expect200With(fake, customersOf({}), purchase, Reason.noPremium);
    assert.equal(fake.docs.size, 0);
  });

  for (const [name, changes] of [
    ["refund", { type: "CANCELLATION", cancel_reason: "CUSTOMER_SUPPORT" }],
    ["expiration", { type: "EXPIRATION" }],
    [
      "transfer",
      { type: "TRANSFER", transferred_from: ["u1"], transferred_to: ["u2"] },
    ],
  ] as const) {
    test(`${name}: read before the older purchase's read is written, it still ends Premium`, async (t) => {
      const start = readAt;
      t.mock.timers.enable({ apis: ["Date"], now: start });
      const fake = fakeStore();
      const ended = event(purchase, {
        ...changes,
        id: "ended",
        event_timestamp_ms: start + 1000,
      });
      const ends: StoredEntitlement = {
        premium: false,
        expiresAtMs: start + 1000,
        readAtMs: start + 2000,
        lastEventMs: start + 1000,
        lastEventIds: ["ended"],
      };
      // The purchase's read has its answer when the Premium ends, and is
      // written only after that.
      const slow: CustomerSource = {
        async customer() {
          t.mock.timers.setTime(start + 2000);
          await expect200With(fake, customersOf({}), ended, Reason.applied);
          assert.deepEqual(doc(fake), ends);
          return premiumCustomer;
        },
      };
      await expect200With(
        fake,
        slow,
        event(purchase, { id: "bought", event_timestamp_ms: start - 1000 }),
        Reason.applied,
      );
      assert.deepEqual(doc(fake), ends);
      // Nor does a transfer's new owner get a record without Premium.
      assert.equal(fake.docs.size, 1);
    });
  }

  test("a cancellation that is no refund writes nothing without Premium and a record", async () => {
    const fake = fakeStore();
    const cancelled = event(purchase, {
      type: "CANCELLATION",
      cancel_reason: "UNSUBSCRIBE",
    });
    await expect200With(fake, customersOf({}), cancelled, Reason.noPremium);
    assert.equal(fake.docs.size, 0);
  });

  test("RevenueCat failing applies the payload until the retry has read it", async () => {
    const fake = fakeStore();
    // Every delivery again of the same event leaves the same behind.
    for (let delivery = 0; delivery < 6; delivery++) {
      await expectRetry(fake, purchase);
      assert.equal(doc(fake)?.expiresAtMs, purchase.expiration_at_ms);
      assert.deepEqual(doc(fake)?.lastEventIds, [purchase.id]);
      assert.equal(fake.records.size, 1);
    }
    const revenueCat = customersOf({ u1: premiumCustomer });
    await expect200With(fake, revenueCat, purchase, Reason.applied);
    assert.equal(doc(fake)?.expiresAtMs, until);
    assert.equal(fake.records.size, 1);
  });

  test("a plan change read slowly beside the old plan's end keeps Premium", async (t) => {
    const start = readAt;
    t.mock.timers.enable({ apis: ["Date"], now: start });
    const fake = fakeStore();
    fake.docs.set("u1", {
      premium: true,
      expiresAtMs: start + 500,
      productId: "com.subscription.monthly",
      lastEventMs: start - 30 * day,
      lastEventIds: ["monthly"],
    });
    const yearly = event(purchase, {
      id: "yearly",
      product_id: "com.subscription.yearly",
      event_timestamp_ms: start - 1000,
    });
    const ended = event(samples.EXPIRATION, {
      id: "ended",
      app_user_id: "u1",
      product_id: "com.subscription.monthly",
      event_timestamp_ms: start + 500,
      expiration_at_ms: start + 500,
    });
    // The purchase's read is on its way when the old plan ends, and the
    // read for that fails.
    const slow: CustomerSource = {
      async customer() {
        t.mock.timers.setTime(start + 1000);
        await expectRetry(fake, ended);
        return premiumCustomer;
      },
    };
    await expect200With(fake, slow, yearly, Reason.applied);
    // The ended plan's payload held meanwhile; its retry reads the truth.
    t.mock.timers.setTime(start + 150_000);
    const revenueCat = customersOf({ u1: premiumCustomer });
    await expect200With(fake, revenueCat, ended, Reason.applied);
    assert.equal(doc(fake)?.premium, true);
    assert.equal(doc(fake)?.expiresAtMs, until);
    assert.equal(doc(fake)?.productId, "com.subscription.yearly");
  });

  test("TRANSFER rewrites both owners from RevenueCat", async () => {
    const fake = fakeStore({ users: ["u2"] });
    const revenueCat = customersOf({ u2: premiumCustomer });
    await expect200With(fake, revenueCat, samples.TRANSFER, Reason.applied);
    assert.deepEqual(revenueCat.asked, ["u2"]);
    assert.equal(doc(fake, "u2")?.premium, true);
    assert.equal(doc(fake, "u2")?.expiresAtMs, until);
  });

  test("TRANSFER: the old owner loses Premium RevenueCat moved away", async () => {
    const fake = fakeStore();
    await expect200(fake, purchase, Reason.applied);
    const revenueCat = customersOf({ u2: premiumCustomer });
    await expect200With(fake, revenueCat, samples.TRANSFER, Reason.applied);
    assert.equal(doc(fake, "u1")?.premium, false);
    assert.equal(doc(fake, "u2")?.premium, true);
  });

  test("TRANSFER with RevenueCat failing is retried", async () => {
    const fake = fakeStore({ users: ["u2"] });
    const response = await deliverWith(fake, failingCustomers, samples.TRANSFER);
    assert.equal(response.status, 500);
  });
});

describe("customerPremium", () => {
  const at = Date.UTC(2026, 0, 1);

  test("a lifetime entitlement never expires; the longest store subscription names the product", () => {
    assert.deepEqual(
      customerPremium(
        {
          premium: { expiresAtMillis: null },
          subscriptions: [
            subscription("monthly", at + day),
            subscription("yearly", at + 300 * day),
            subscription("old", at + 900 * day, { givesAccess: false }),
            promotionalGrant(at + 999 * day),
          ],
        },
        at,
      ),
      { premium: true, expiresAtMs: NEVER_EXPIRES_MS, productId: "yearly" },
    );
  });

  test("promotional Premium alone has no product; no customer has no Premium", () => {
    assert.deepEqual(
      customerPremium(
        {
          premium: { expiresAtMillis: at + day },
          subscriptions: [promotionalGrant(at + day)],
        },
        at,
      ),
      { premium: true, expiresAtMs: at + day },
    );
    assert.deepEqual(customerPremium(null, at), {
      premium: false,
      expiresAtMs: at,
    });
  });
});

describe("planSync", () => {
  const at = Date.UTC(2026, 0, 1);
  const stored: StoredEntitlement = {
    premium: true,
    expiresAtMs: at + day,
    productId: "monthly",
    lastEventMs: at - day,
    lastEventIds: ["e1"],
  };

  test("without an event the stored order stays; ended Premium keeps its earlier end", () => {
    const plan = planSync(
      { customers: new Map([["u1", null]]), atMs: at },
      new Map([["u1", { ...stored, expiresAtMs: at - hour }]]),
      at,
    );
    assert.deepEqual(plan.writes.get("u1"), {
      premium: false,
      expiresAtMs: at - hour,
      readAtMs: at,
      lastEventMs: at - day,
      lastEventIds: ["e1"],
    });
  });

  test("a first sync without an event has no event time", () => {
    const customer = {
      premium: { expiresAtMillis: at + day },
      subscriptions: [],
    };
    const plan = planSync(
      { customers: new Map([["u1", customer]]), atMs: at },
      new Map(),
      at,
    );
    assert.deepEqual(plan.writes.get("u1"), {
      premium: true,
      expiresAtMs: at + day,
      readAtMs: at,
      lastEventMs: 0,
      lastEventIds: [],
    });
  });

  test("only a later read, or an event that happened later, outlives a read", () => {
    const premiumAfter = (changes: Partial<StoredEntitlement>) =>
      planSync(
        { customers: new Map([["u1", null]]), atMs: at },
        new Map([["u1", { ...stored, ...changes }]]),
        at,
      ).writes.get("u1")?.premium;
    // As every record was before the time of the read was kept.
    assert.equal(premiumAfter({}), false);
    assert.equal(premiumAfter({ readAtMs: at }), false);
    assert.equal(premiumAfter({ readAtMs: at + 1 }), true);
    assert.equal(premiumAfter({ lastEventMs: at + 1 }), true);
    // Not a time an event can have happened at: it must not hold for good.
    assert.equal(premiumAfter({ lastEventMs: Date.now() + day }), false);
  });

  test("an event applied from its payload keeps the time of the read", () => {
    const parsed = parseEvent(webhookBody(samples.RENEWAL));
    assert.ok(parsed);
    for (const lastEventMs of [parsed.timestampMs - 1, parsed.timestampMs]) {
      const { writes } = planUpdate(parsed, "u1", {
        ...stored,
        readAtMs: at,
        lastEventMs,
      });
      assert.equal(writes.get("u1")?.readAtMs, at);
    }
  });
});

describe("failures", () => {
  test("Auth or Firestore failing is a 500, so RevenueCat retries", async () => {
    for (const failing of ["userExists", "apply", "record"] as const) {
      const fake = fakeStore({ failing });
      const response = await deliver(
        fake,
        post(webhookBody(samples.INITIAL_PURCHASE)),
      );
      assert.deepEqual(response, {
        status: 500,
        body: { reason: Reason.retry },
      });
    }
  });
});

describe("revenueEvents", () => {
  test("a trial purchase is recorded with its period, user and price", async () => {
    const fake = fakeStore();
    const trial = event(samples.INITIAL_PURCHASE, {
      period_type: "TRIAL",
      price: 0,
    });
    await expect200(fake, trial, Reason.applied);
    assert.deepEqual(fake.records.get(samples.INITIAL_PURCHASE.id), {
      type: "INITIAL_PURCHASE",
      periodType: "TRIAL",
      appUserId: "u1",
      productId: "com.subscription.weekly",
      store: "APP_STORE",
      environment: "PRODUCTION",
      atMillis: samples.INITIAL_PURCHASE.event_timestamp_ms,
      priceUsd: 0,
    });
  });

  test("a renewal carries isTrialConversion; no price is null", async () => {
    const fake = fakeStore();
    await expect200(
      fake,
      event(samples.RENEWAL, { is_trial_conversion: true }),
      Reason.applied,
    );
    const record = fake.records.get(samples.RENEWAL.id);
    assert.equal(record?.isTrialConversion, true);
    assert.equal(record?.priceUsd, null);
  });

  test("only RENEWAL has isTrialConversion", async () => {
    const fake = fakeStore();
    await expect200(
      fake,
      event(samples.INITIAL_PURCHASE, { is_trial_conversion: true }),
      Reason.applied,
    );
    const record = fake.records.get(samples.INITIAL_PURCHASE.id);
    assert.ok(record && !("isTrialConversion" in record));
  });

  test("a refund and a billing issue are marked; a cancellation is not", async () => {
    const fake = fakeStore();
    // Recorded whatever they change; the two samples share an id.
    for (const sample of [
      event(samples.REFUND, { id: "refund" }),
      samples.BILLING_ISSUE,
      samples.CANCELLATION,
    ]) {
      await deliver(fake, post(webhookBody(sample)));
    }
    assert.equal(fake.records.get("refund")?.billingProblem, "refund");
    assert.equal(
      fake.records.get(samples.BILLING_ISSUE.id)?.billingProblem,
      "billing-issue",
    );
    const cancellation = fake.records.get(samples.CANCELLATION.id);
    assert.ok(cancellation && !("billingProblem" in cancellation));
  });

  test("the uid comes from the aliases when app_user_id is anonymous", async () => {
    const fake = fakeStore();
    await expect200(fake, samples.CANCELLATION, Reason.applied);
    assert.equal(fake.records.get(samples.CANCELLATION.id)?.appUserId, "u1");
  });

  test("a deleted user's events are recorded without their uid; redelivery rewrites", async () => {
    const fake = fakeStore({ users: [] });
    const renewal = event(samples.RENEWAL, { price: 9.99 });
    await expect200(fake, renewal, Reason.deletedUser);
    await expect200(fake, renewal, Reason.deletedUser);
    assert.equal(fake.records.size, 1);
    const record = fake.records.get(samples.RENEWAL.id);
    assert.equal(record?.appUserId, null);
    assert.equal(record?.priceUsd, 9.99);
    // Named only among the aliases.
    await expect200(fake, samples.CANCELLATION, Reason.deletedUser);
    assert.ok(!JSON.stringify([...fake.records.values()]).includes("u1"));
  });

  test("an account deleted while its event was recorded leaves no uid", async () => {
    const fake = fakeStore();
    const { record } = fake.store;
    fake.store.record = async (id, value) => {
      // `deleteAccount` clears the uid from what it finds, then the write
      // of it lands: the user was still there when it was decided.
      if (value.appUserId !== null) fake.users.delete("u1");
      await record(id, value);
    };
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.deletedUser);
    assert.equal(
      fake.records.get(samples.INITIAL_PURCHASE.id)?.appUserId,
      null,
    );
  });

  test("while Auth cannot tell, the event is kept without the uid until the retry", async () => {
    const fake = fakeStore();
    const { userExists } = fake.store;
    fake.store.userExists = async () => {
      throw new Error("auth down");
    };
    const request = post(webhookBody(samples.INITIAL_PURCHASE));
    assert.equal((await deliver(fake, request)).status, 500);
    const { id } = samples.INITIAL_PURCHASE;
    assert.equal(fake.records.get(id)?.appUserId, null);
    fake.store.userExists = userExists;
    await expect200(fake, samples.INITIAL_PURCHASE, Reason.applied);
    assert.equal(fake.records.get(id)?.appUserId, "u1");
  });

  test("ignored types and refused requests record nothing", async () => {
    const fake = fakeStore();
    const testEvent = { ...samples.INITIAL_PURCHASE, type: "TEST" };
    await expect200(fake, testEvent, Reason.testEvent);
    await deliver(
      fake,
      post(webhookBody(samples.INITIAL_PURCHASE), { authorization: "x" }),
    );
    assert.equal(fake.records.size, 0);
  });

  test("an id that cannot name a document is not an event", async () => {
    const fake = fakeStore();
    const response = await deliver(
      fake,
      post(webhookBody(event(samples.INITIAL_PURCHASE, { id: "a/b" }))),
    );
    assert.equal(response.status, 400);
    assert.equal(fake.records.size, 0);
  });
});
