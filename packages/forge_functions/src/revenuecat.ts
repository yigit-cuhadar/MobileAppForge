/** The app's RevenueCat project. */
export interface RevenueCatProject {
  /** The project's id in API v2, `proj…`. */
  projectId: string;
  /** The lookup key of the entitlement that is Premium, e.g. `premium`. */
  entitlement: string;
  /** That entitlement's id in API v2, `entl…`. */
  entitlementId: string;
  /** The name of the secret holding an API v2 secret key. */
  apiKeySecret: string;
}

/** Where the app keeps what RevenueCat tells it, in Firestore. */
export interface PremiumData {
  /** The collection of entitlements by uid the webhook writes. */
  entitlements: string;
  /** The collection of RevenueCat events the webhook keeps. */
  revenueEvents: string;
}

/** The project's API v2 address. */
export const projectUrl = (projectId: string) =>
  `https://api.revenuecat.com/v2/projects/${projectId}`;
