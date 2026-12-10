import { BigQuery } from "@google-cloud/bigquery";
import { getFirestore } from "firebase-admin/firestore";
import { logger } from "firebase-functions/v2";

import { NOT_ADMIN } from "../admin";
import { RevenueCatProject } from "../revenuecat";
import { dayAt, endingAt } from "./dates";
import {
  FunnelStep,
  PaywallTest,
  ReportContext,
  ReportMetrics,
  ReportSource,
  buildReport,
  buildRetention,
} from "./report";
import { RevenueSnapshot, fetchOverview } from "./revenuecat_metrics";
import {
  DashboardProject,
  Warehouse,
  bigQueryWarehouse,
  eventDays,
  projectConfig,
  warehouseSource,
} from "./warehouse";

/** `details.reason` of a refusal, which the panel maps on. */
export const Reason = {
  notAdmin: NOT_ADMIN,
  invalidInput: "invalid-input",
  /** No Analytics export has landed yet. */
  noData: "no-data",
} as const;

/** The preset periods, in days, stored as `dashboard/p<days>`. */
export const PRESETS = [7, 30, 90];

/** `<collection>/status`. */
export interface DashboardStatus {
  /** The latest day with Analytics data, null before the first export. */
  lastDay: string | null;
  updatedAtMillis: number;
  state: "ok" | "no-data" | "error";
  /** The parts that failed, when any did. */
  message?: string;
}

export interface DashboardDeps {
  /** The first and latest day with Analytics data; null when none. */
  eventDays(): Promise<{ first: string; last: string } | null>;
  source: ReportSource;
  metrics: ReportMetrics<unknown>;
  context: Omit<ReportContext, "first" | "last">;
  /** Where the reports are written, as [refreshDashboard] says. */
  collections: DashboardCollections;
  /** Null where the project takes no RevenueCat overview. */
  fetchRevenue: (() => Promise<RevenueSnapshot>) | null;
  /** Sets the Firestore document at [path]. */
  write(path: string, data: object): Promise<void>;
  nowMillis: number;
}

/** Where the dashboard is kept in Firestore. */
export interface DashboardCollections {
  /**
   * The panel's documents: `revenue`, `p<days>` of each preset,
   * `retention` and `status`.
   */
  dashboard: string;
  /** A RevenueCat snapshot by day, the MRR tiles' history. */
  revenueSnapshots: string;
}

/**
 * Stores the revenue snapshot, the preset reports and retention, then
 * the status. Each part is tried on its own: a failing one is named in
 * the status and leaves the others, and its own previous document, as
 * they are.
 */
export async function refreshDashboard(
  deps: DashboardDeps,
): Promise<DashboardStatus> {
  const { dashboard, revenueSnapshots } = deps.collections;
  const failures: string[] = [];
  const fail = (part: string, error: unknown) => {
    logger.error("dashboard part failed", { part, error: String(error) });
    failures.push(`${part}: ${error instanceof Error ? error.message : error}`);
  };
  const attempt = (part: string, work: () => Promise<void>) =>
    work().catch((error: unknown) => fail(part, error));

  // First, so the reports' MRR tile already finds today's snapshot.
  const fetchRevenue = deps.fetchRevenue;
  if (fetchRevenue) {
    await attempt("revenue", async () => {
      const snapshot = await fetchRevenue();
      const day = dayAt(deps.nowMillis, deps.context.timeZone);
      const stored = { ...snapshot, day, takenAtMillis: deps.nowMillis };
      await deps.write(`${revenueSnapshots}/${day}`, stored);
      await deps.write(`${dashboard}/revenue`, stored);
    });
  }

  // Undefined when BigQuery could not tell.
  const days = await deps
    .eventDays()
    .catch((error: unknown) => fail("analytics", error));
  if (days) {
    const context = { ...deps.context, ...days };
    for (const preset of PRESETS) {
      await attempt(`p${preset}`, async () => {
        const range = endingAt(days.last, preset);
        await deps.write(
          `${dashboard}/p${preset}`,
          await buildReport(deps.source, range, context, deps.metrics),
        );
      });
    }
    await attempt("retention", async () => {
      await deps.write(
        `${dashboard}/retention`,
        await buildRetention(deps.source, days.last),
      );
    });
  }

  const status: DashboardStatus = {
    lastDay: days?.last ?? null,
    updatedAtMillis: deps.nowMillis,
    state: failures.length > 0 ? "error" : days === null ? "no-data" : "ok",
    ...(failures.length > 0 ? { message: failures.join("\n") } : {}),
  };
  await deps.write(`${dashboard}/status`, status);
  return status;
}

/** The app's dashboard: where its numbers are and what it adds. */
export interface DashboardConfig {
  region: string;
  /** The zone of the nightly run and of the days revenue and crashes fall in. */
  timeZone: string;
  /** When the nightly refresh runs, a cron schedule in [timeZone]. */
  schedule: string;
  /** By Firebase project id; a project not named here has no dashboard. */
  projects: { [projectId: string]: DashboardProject };
  /** Where the Analytics exports land, e.g. the `EU` multi-region. */
  location: string;
  /**
   * Crashlytics' batch tables, one per app: the app id with dots as
   * underscores, then the platform (`com_example_app_IOS`).
   */
  crashlyticsTables: string[];
  /** The install funnel's steps, in order. */
  funnel: FunnelStep[];
  /** The paywall A/B test whose arms every report counts, if any. */
  paywallTest?: PaywallTest;
  /** The app's own metrics, on its Analytics export. */
  metrics(warehouse: Warehouse): ReportMetrics<unknown>;
  /**
   * The app's RevenueCat project. Without it no secret is needed and no
   * project takes the overview, whatever its `revenue`.
   */
  revenueCat?: RevenueCatProject;
  /**
   * The collection of RevenueCat events the webhook keeps; without it the
   * reports count no trials, payments or revenue.
   */
  revenueEvents?: string;
  collections: DashboardCollections;
}

/** The report context of [config] on a project's [environments]. */
export const reportContext = (
  config: DashboardConfig,
  environments: string[],
): DashboardDeps["context"] => ({
  environments,
  timeZone: config.timeZone,
  funnel: config.funnel,
  ...(config.paywallTest ? { paywallTest: config.paywallTest } : {}),
});

/**
 * RevenueCat's overview of [revenueCat] with [apiKey], when the project
 * takes it ([revenue]) and the app has RevenueCat and the key; else null.
 */
export const revenueFetcher = (
  revenueCat: RevenueCatProject | undefined,
  revenue: boolean,
  apiKey: (() => string) | null,
): DashboardDeps["fetchRevenue"] =>
  revenueCat && revenue && apiKey
    ? () => fetchOverview(revenueCat.projectId, apiKey())
    : null;

/**
 * [DashboardDeps] on this project's BigQuery, Firestore and RevenueCat;
 * [apiKey] reads the overview where the project takes it, none without.
 */
export const liveDeps = (
  config: DashboardConfig,
  apiKey: (() => string) | null,
): DashboardDeps => {
  const project = projectConfig(config.projects);
  const bigQuery = new BigQuery({ projectId: project.projectId });
  const db = getFirestore();
  const where = {
    projectId: project.projectId,
    analytics: project.analytics,
    location: config.location,
  };
  return {
    eventDays: () => eventDays(bigQuery, project.analytics),
    source: warehouseSource(bigQuery, db, {
      ...where,
      crashlyticsTables: config.crashlyticsTables,
      funnel: config.funnel,
      timeZone: config.timeZone,
      ...(config.revenueEvents ? { revenueEvents: config.revenueEvents } : {}),
      revenueSnapshots: config.collections.revenueSnapshots,
    }),
    metrics: config.metrics(bigQueryWarehouse(bigQuery, where)),
    context: reportContext(config, project.environments),
    collections: config.collections,
    fetchRevenue: revenueFetcher(config.revenueCat, project.revenue, apiKey),
    async write(path, data) {
      await db.doc(path).set(data);
    },
    nowMillis: Date.now(),
  };
};
