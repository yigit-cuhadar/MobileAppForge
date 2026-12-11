import { Firestore } from "firebase-admin/firestore";

import { BillingProblem, RevenueEventRecord } from "../revenuecat_webhook";

/** How many of the latest refunds and billing issues the panel lists. */
export const BILLING_EVENTS = 20;

/** A refund or a failed charge, as the Dashboard lists it. */
export interface BillingEvent {
  atMillis: number;
  /** Null once the account is deleted, or when the event named no uid. */
  uid: string | null;
  productId: string | null;
  kind: BillingProblem;
}

/** Every refund and billing issue the webhook kept. */
export type BillingEvents = () => Promise<
  Pick<
    RevenueEventRecord,
    "atMillis" | "appUserId" | "productId" | "environment" | "billingProblem"
  >[]
>;

/**
 * The latest [BILLING_EVENTS] refunds and billing issues of the project's
 * [environments], newest first.
 */
export async function billingEventsOf(
  environments: string[],
  events: BillingEvents,
): Promise<{ events: BillingEvent[] }> {
  const latest = (await events())
    .filter(
      (e) =>
        e.billingProblem !== undefined &&
        e.environment !== null &&
        environments.includes(e.environment),
    )
    .sort((a, b) => b.atMillis - a.atMillis)
    .slice(0, BILLING_EVENTS);
  return {
    events: latest.map((e) => ({
      atMillis: e.atMillis,
      uid: e.appUserId,
      productId: e.productId,
      kind: e.billingProblem as BillingProblem,
    })),
  };
}

/**
 * [BillingEvents] in [collection]. They are few, so all are read and
 * sorted here rather than through a composite index.
 */
export const firestoreBillingEvents =
  (db: Firestore, collection: string): BillingEvents =>
  async () => {
    const problems: BillingProblem[] = ["refund", "billing-issue"];
    const snapshot = await db
      .collection(collection)
      .where("billingProblem", "in", problems)
      .get();
    return snapshot.docs.map((doc) => doc.data() as RevenueEventRecord);
  };
