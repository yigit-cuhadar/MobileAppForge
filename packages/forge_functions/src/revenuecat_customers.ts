import { RevenueCatProject, projectUrl } from "./revenuecat";

/** A RevenueCat API refusal, with its exact answer for the logs. */
export class RevenueCatError extends Error {
  constructor(
    readonly path: string,
    readonly status: number,
    readonly body: string,
  ) {
    super(`RevenueCat ${path} answered ${status}`);
  }
}

/** One of the customer's subscriptions, promotional grants included. */
export interface Subscription {
  /** `app_store`, `play_store`, `promotional`, ... */
  store: string;
  /** `trialing`, `active`, `expired`, `in_grace_period`, ... */
  status: string;
  givesAccess: boolean;
  /** Null for a promotional grant. */
  productId: string | null;
  /** Null while paused indefinitely. */
  periodEndsAtMillis: number | null;
  /** `will_renew`, `will_not_renew`, ... */
  autoRenewal: string;
}

/** What RevenueCat knows of a customer (app user id = Firebase uid). */
export interface Customer {
  /** Premium while active; `expiresAtMillis` null never ends. */
  premium: { expiresAtMillis: number | null } | null;
  subscriptions: Subscription[];
}

/** Promotional Premium in RevenueCat for a Firebase uid. */
export interface PremiumGrants {
  /** Null when RevenueCat has no such customer. */
  customer(uid: string): Promise<Customer | null>;
  /**
   * Grants Premium until [expiresAtMillis], making the customer when
   * RevenueCat has none; a store subscription stays.
   */
  grant(uid: string, expiresAtMillis: number): Promise<void>;
  /** Ends every promotional grant of Premium now; none for no customer. */
  revoke(uid: string): Promise<void>;
}

type Json = { [key: string]: unknown };

const asObject = (value: unknown): Json =>
  typeof value === "object" && value !== null ? (value as Json) : {};

const items = (value: unknown): Json[] => {
  const list = asObject(value).items;
  return Array.isArray(list) ? list.map(asObject) : [];
};

const text = (value: unknown): string | null =>
  typeof value === "string" ? value : null;

const millis = (value: unknown): number | null =>
  typeof value === "number" ? value : null;

/** A customer response and its subscriptions response as a [Customer]. */
export function parseCustomer(
  customer: unknown,
  subscriptions: unknown,
  premiumId: string,
): Customer {
  const premium = items(asObject(customer).active_entitlements).find(
    (e) => e.entitlement_id === premiumId,
  );
  return {
    premium: premium ? { expiresAtMillis: millis(premium.expires_at) } : null,
    subscriptions: items(subscriptions).map((s) => ({
      store: text(s.store) ?? "unknown",
      status: text(s.status) ?? "unknown",
      givesAccess: s.gives_access === true,
      productId: text(s.product_id),
      periodEndsAtMillis: millis(s.current_period_ends_at),
      autoRenewal: text(s.auto_renewal_status) ?? "unknown",
    })),
  };
}

/** [PremiumGrants] on [project]'s API v2 with a secret key ([apiKey]). */
export function revenueCatGrants(
  project: Pick<RevenueCatProject, "projectId" | "entitlementId">,
  apiKey: string,
  fetcher: typeof fetch,
): PremiumGrants {
  /** Throws on a refusal other than 404 and the [tolerated] statuses. */
  const request = async (
    path: string,
    body?: object,
    tolerated: number[] = [404],
  ): Promise<{ status: number; json: unknown; raw: string }> => {
    const response = await fetcher(`${projectUrl(project.projectId)}${path}`, {
      method: body ? "POST" : "GET",
      headers: {
        Authorization: `Bearer ${apiKey}`,
        ...(body ? { "Content-Type": "application/json" } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(30_000),
    });
    const raw = await response.text();
    if (!response.ok && !tolerated.includes(response.status)) {
      throw new RevenueCatError(path, response.status, raw);
    }
    return {
      status: response.status,
      json: response.ok && raw ? JSON.parse(raw) : null,
      raw,
    };
  };
  const ok = async (path: string, body?: object) => {
    const { status, json, raw } = await request(path, body);
    if (status === 404) throw new RevenueCatError(path, status, raw);
    return json;
  };
  const customerPath = (uid: string) =>
    `/customers/${encodeURIComponent(uid)}`;
  return {
    async customer(uid) {
      const customer = await request(customerPath(uid));
      if (customer.status === 404) return null;
      const subscriptions = await ok(`${customerPath(uid)}/subscriptions`);
      return parseCustomer(customer.json, subscriptions, project.entitlementId);
    },
    async grant(uid, expiresAtMillis) {
      const path = `${customerPath(uid)}/actions/grant_entitlement`;
      const body = {
        entitlement_id: project.entitlementId,
        expires_at: expiresAtMillis,
      };
      if ((await request(path, body)).status !== 404) return;
      // RevenueCat has a customer only once the app's SDK or this call
      // made one; 409 is a race with the SDK, which made it meanwhile.
      await request("/customers", { id: uid }, [409]);
      await ok(path, body);
    },
    async revoke(uid) {
      const path = `${customerPath(uid)}/actions/revoke_granted_entitlement`;
      const answer = await request(path, {
        entitlement_id: project.entitlementId,
      });
      if (answer.status !== 404) return;
      // An unknown customer has nothing to revoke; any other 404 is real.
      if ((await request(customerPath(uid))).status === 404) return;
      throw new RevenueCatError(path, 404, answer.raw);
    },
  };
}
