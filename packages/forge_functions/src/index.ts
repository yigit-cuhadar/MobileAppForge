/**
 * Shared Cloud Functions (2nd gen) that an app configures and exports:
 * account deletion and guest cleanup, which every app with `functions/`
 * has, and the RevenueCat webhook and admin panel callables it adds when
 * it needs them.
 *
 * ## Wiring
 *
 * The app's `functions/package.json` depends on `forge_functions` by the
 * URL of the `forge_functions-X.Y.Z.tgz` asset of the forge's `vX.Y.Z`
 * release, and on `firebase-admin` and `firebase-functions` itself (peer
 * dependencies here). An upgrade is a new URL and `npm install`; developed
 * together, it points at `file:` this package, built first, with
 * `install-links=true` in `functions/.npmrc`. `src/config.ts` holds one
 * config per function, all with the same `region`, and `src/index.ts`
 * calls `initializeApp()` and exports each function from its factory:
 * `export const deleteAccount = deleteAccountFunction(deleteAccountConfig);`.
 * The export's name is the deployed function's name.
 *
 * ## Exports
 *
 * - deleteAccountFunction (DeleteAccountConfig, AccountData, AppleSignIn):
 *   the callable deleting the caller's account, after revoking Sign in with
 *   Apple. guestCleanupFunction (GuestCleanupConfig): on its `schedule`,
 *   deletes guests unused for `retentionDays`.
 * - revenueCatWebhookFunction (RevenueCatWebhookConfig, RevenueCatProject,
 *   PremiumData): RevenueCat's webhook, public, writing entitlements and
 *   events to Firestore.
 * - sendAnnouncementFunction, cancelAnnouncementFunction and
 *   sendScheduledAnnouncementFunction (AnnouncementsConfig): push
 *   announcements to topics, now or through Cloud Tasks. The task function
 *   must be exported under the name given as `taskFunction`.
 * - sendSupportReplyFunction (SupportReplyConfig): a support reply by Gmail.
 * - appSettingsGetFunction, appSettingsPublishFunction and
 *   appSettingsHistoryFunction (AppSettingsConfig, SettingKeys, KeySpec):
 *   edit the app's Remote Config keys.
 * - adminListUsersFunction and the other admin*Function (AdminUsersConfig,
 *   UserExtras): the panel's Users pages. adminSyncPremiumFunction
 *   rewrites a user's entitlement from RevenueCat, as the webhook does
 *   after each event; a grant or revoke rewrites it too.
 * - dashboardNightlyFunction, dashboardRangeFunction and
 *   dashboardRefreshFunction (DashboardConfig, DashboardProject,
 *   ReportMetrics and the other report types): reports from the BigQuery
 *   exports of Analytics and Crashlytics and from RevenueCat.
 *   dashboardBillingFunction lists the latest refunds and billing issues
 *   in `revenueEvents`.
 * - requireAdmin and NOT_ADMIN, for the app's own admin callables.
 *
 * Every admin callable refuses a caller without the `admin` custom claim.
 * A refusal the app acts on carries `details.reason`; the app maps on that,
 * never on the message.
 *
 * ## Secrets and IAM
 *
 * The config names each secret; it is set in the Firebase project with
 * `firebase functions:secrets:set` before the function that uses it is
 * deployed:
 * - deleteAccountFunction: `apple.keySecret`, the Sign in with Apple .p8.
 * - revenueCatWebhookFunction: `authorizationSecret`, the exact
 *   `Authorization` header set on the webhook in RevenueCat, and
 *   `revenueCat.apiKeySecret`, a RevenueCat API v2 secret key with
 *   `customer_information:customers:read` and
 *   `customer_information:subscriptions:read`, with which it reads the
 *   customer after each event.
 * - The admin*Function callables, dashboardNightlyFunction and
 *   dashboardRefreshFunction: `revenueCat.apiKeySecret`, when their config
 *   has `revenueCat`. Without it they need no secret, the dashboard takes
 *   no revenue, and the app exports none of adminGrantPremiumFunction,
 *   adminRevokePremiumFunction and adminSyncPremiumFunction.
 * - sendSupportReplyFunction: `passwordSecret`, the Gmail app password of
 *   `from`.
 *
 * Scheduled announcements need grants for the default compute service
 * account: Cloud Tasks Enqueuer and Task Deleter on the project, Service
 * Account User on itself, and Cloud Run Invoker on the task function's
 * service.
 */

export { NOT_ADMIN, requireAdmin } from "./admin";
export { AppleSignIn } from "./apple";
export { PremiumData, RevenueCatProject } from "./revenuecat";

export {
  AccountData,
  DeleteAccountConfig,
  deleteAccountFunction,
} from "./delete_account";
export { GuestCleanupConfig, guestCleanupFunction } from "./guest_cleanup";
export {
  RevenueCatWebhookConfig,
  revenueCatWebhookFunction,
} from "./revenuecat_webhook";

export {
  AnnouncementsConfig,
  sendAnnouncementFunction,
} from "./send_announcement";
export { cancelAnnouncementFunction } from "./cancel_announcement";
export { sendScheduledAnnouncementFunction } from "./send_scheduled_announcement";
export {
  SupportReplyConfig,
  sendSupportReplyFunction,
} from "./send_support_reply";

export {
  AppSettingsConfig,
  KeySpec,
  SettingKeys,
  appSettingsGetFunction,
  appSettingsHistoryFunction,
  appSettingsPublishFunction,
} from "./app_settings/settings";

export { UserExtras } from "./users/users";
export {
  AdminUsersConfig,
  adminDeleteUserFunction,
  adminFindUserFunction,
  adminGetUserFunction,
  adminGrantPremiumFunction,
  adminListUsersFunction,
  adminRevokePremiumFunction,
  adminSetAdminFunction,
  adminSyncPremiumFunction,
} from "./users/functions";

export { DayRange } from "./dashboard/dates";
export {
  AppReport,
  Funnel,
  FunnelStep,
  Measured,
  PaywallTest,
  ReportMetrics,
  Tile,
  share,
} from "./dashboard/report";
export { DashboardCollections, DashboardConfig } from "./dashboard/run";
export { DashboardProject, Warehouse } from "./dashboard/warehouse";
export {
  dashboardBillingFunction,
  dashboardNightlyFunction,
  dashboardRangeFunction,
  dashboardRefreshFunction,
} from "./dashboard/functions";
