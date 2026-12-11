import { logger } from "firebase-functions/v2";
import { defineSecret } from "firebase-functions/params";
import { onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { getFirestore } from "firebase-admin/firestore";

import { requireAdmin } from "../admin";
import { billingEventsOf, firestoreBillingEvents } from "./billing";
import { rangeReportOf } from "./dashboard_range";
import { DashboardConfig, liveDeps, refreshDashboard } from "./run";
import { projectConfig } from "./warehouse";

/** The RevenueCat key's secret; none when the app has no RevenueCat. */
const revenueCatKey = (config: DashboardConfig) =>
  config.revenueCat ? defineSecret(config.revenueCat.apiKeySecret) : null;

/** Every morning at `schedule`, after the night's Analytics export. */
export function dashboardNightlyFunction(config: DashboardConfig) {
  const apiKey = revenueCatKey(config);
  return onSchedule(
    {
      region: config.region,
      schedule: config.schedule,
      timeZone: config.timeZone,
      secrets: apiKey ? [apiKey] : [],
      timeoutSeconds: 540,
    },
    async () => {
      const status = await refreshDashboard(
        liveDeps(config, apiKey ? () => apiKey.value() : null),
      );
      logger.info("dashboard refreshed", status);
    },
  );
}

/** The report of an admin's range of days, queried now. */
export const dashboardRangeFunction = (config: DashboardConfig) =>
  onCall({ region: config.region, timeoutSeconds: 300 }, (request) =>
    rangeReportOf(
      request.auth,
      request.data,
      // A range reads no RevenueCat overview, so it has no key.
      liveDeps(config, null),
    ),
  );

/** The nightly refresh on an admin's demand; answers with its status. */
export function dashboardRefreshFunction(config: DashboardConfig) {
  const apiKey = revenueCatKey(config);
  return onCall(
    {
      region: config.region,
      secrets: apiKey ? [apiKey] : [],
      timeoutSeconds: 540,
    },
    async (request) => {
      requireAdmin(request.auth);
      return refreshDashboard(
        liveDeps(config, apiKey ? () => apiKey.value() : null),
      );
    },
  );
}

/**
 * The latest refunds and billing issues in `revenueEvents`, of the
 * project's environments, read now; none without `revenueEvents`.
 */
export const dashboardBillingFunction = (config: DashboardConfig) =>
  onCall({ region: config.region }, (request) => {
    requireAdmin(request.auth);
    const collection = config.revenueEvents;
    return billingEventsOf(
      projectConfig(config.projects).environments,
      collection === undefined
        ? async () => []
        : firestoreBillingEvents(getFirestore(), collection),
    );
  });
