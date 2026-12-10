import { BigQuery } from "@google-cloud/bigquery";
import { FieldPath, Firestore } from "firebase-admin/firestore";

import { addDays, DayRange, suffixOf } from "./dates";
import {
  ArmRow,
  CohortRow,
  CrashCounts,
  DayRow,
  Funnel,
  FunnelStep,
  PaywallTest,
  ReportSource,
  RevenueEventRow,
} from "./report";

/** A project's Analytics export and what counts there. */
export interface DashboardProject {
  /** The export's dataset, `analytics_<property id>`. */
  analytics: string;
  /** RevenueCat environments whose purchases count. */
  environments: string[];
  /**
   * Whether the project takes RevenueCat's overview. A RevenueCat project
   * serves every Firebase project, so only one should; another's panel
   * would show its revenue as its own.
   */
  revenue: boolean;
}

const CRASHLYTICS = "firebase_crashlytics";

const DAILY_TABLE = /^events_(\d{4})(\d{2})(\d{2})$/;

/** [projects]' configuration of [projectId], this project by default. */
export const projectConfig = (
  projects: { [projectId: string]: DashboardProject },
  projectId = process.env.GCLOUD_PROJECT,
) => {
  const config = projectId === undefined ? undefined : projects[projectId];
  if (config === undefined || projectId === undefined) {
    throw new Error(`No dashboard configuration for project ${projectId}.`);
  }
  return { projectId, ...config };
};

/** The table of every day's Analytics events, for a query. */
export const eventsTable = (project: string, analytics: string) =>
  `\`${project}.${analytics}.events_*\``;

/**
 * Limits a query of [eventsTable] to the days from `@from` to `@to`.
 * Intraday tables (`events_intraday_…`) sort after every date.
 */
export const IN_RANGE = "_TABLE_SUFFIX BETWEEN @from AND @to";

const NAME = /^[A-Za-z_][A-Za-z0-9_]*$/;

/** [steps], or an error when a name could change the SQL. */
const checked = (steps: FunnelStep[]) => {
  for (const { field, event } of steps) {
    if (!NAME.test(field) || !NAME.test(event)) {
      throw new Error(`Not a funnel step: ${field}, ${event}.`);
    }
  }
  return steps;
};

/** A string event parameter of a row of the events table, by `@` [key]. */
const param = (key: string) =>
  `(SELECT value.string_value FROM UNNEST(event_params) WHERE key = @${key})`;

/** The query parameters of [sql]'s `paywallArms`, with their array types. */
export const paywallParams = (test: PaywallTest) => ({
  params: {
    viewEvent: test.viewEvent,
    purchaseEvent: test.purchaseEvent,
    armParam: test.armParam,
    planParam: test.planParam,
    arms: test.arms,
    plans: test.plans,
  },
  types: { arms: ["STRING"], plans: ["STRING"] },
});

/** The SQL of every report query; `@` names are query parameters. */
export const sql = (project: string, analytics: string, funnel: FunnelStep[]) => {
  const events = eventsTable(project, analytics);
  const inRange = IN_RANGE;
  const steps = checked(funnel);
  return {
    daily: `
      SELECT FORMAT_DATE('%F', PARSE_DATE('%Y%m%d', event_date)) AS day,
        COUNT(DISTINCT user_pseudo_id) AS active,
        COUNTIF(event_name = 'first_open') AS installs
      FROM ${events}
      WHERE ${inRange}
      GROUP BY day`,
    activeUsers: `
      SELECT COUNT(DISTINCT user_pseudo_id) AS users
      FROM ${events}
      WHERE ${inRange}`,
    // The user id is set after first_open, so it is read from later events.
    funnel: `
      WITH installs AS (
        SELECT DISTINCT user_pseudo_id
        FROM ${events}
        WHERE ${inRange} AND event_name = 'first_open'
      ),
      later AS (
        SELECT user_pseudo_id,${steps
          .map(
            ({ event }, i) => `
          LOGICAL_OR(event_name = '${event}') AS step_${i},`,
          )
          .join("")}
          ARRAY_AGG(user_id IGNORE NULLS ORDER BY event_timestamp DESC LIMIT 1)[SAFE_OFFSET(0)] AS uid
        FROM ${events}
        WHERE _TABLE_SUFFIX BETWEEN @from AND @last
          AND user_pseudo_id IN (SELECT user_pseudo_id FROM installs)
        GROUP BY user_pseudo_id
      )
      SELECT COUNT(*) AS installed,${steps
        .map(
          ({ field }, i) => `
        COUNTIF(later.step_${i}) AS ${field},`,
        )
        .join("")}
        COUNTIF(later.uid IN UNNEST(@trialUids)) AS trialStarted,
        COUNTIF(later.uid IN UNNEST(@paidUids)) AS paid
      FROM installs LEFT JOIN later USING (user_pseudo_id)`,
    cohorts: `
      WITH firsts AS (
        SELECT user_pseudo_id, MIN(PARSE_DATE('%Y%m%d', event_date)) AS first_day
        FROM ${events}
        WHERE ${inRange} AND event_name = 'first_open'
        GROUP BY user_pseudo_id
      ),
      active AS (
        SELECT DISTINCT user_pseudo_id, PARSE_DATE('%Y%m%d', event_date) AS day
        FROM ${events}
        WHERE _TABLE_SUFFIX BETWEEN @from AND @last
      ),
      returns AS (
        SELECT firsts.user_pseudo_id, DATE_DIFF(active.day, firsts.first_day, DAY) AS n
        FROM firsts JOIN active USING (user_pseudo_id)
        WHERE DATE_DIFF(active.day, firsts.first_day, DAY) IN (1, 7, 30)
      )
      SELECT FORMAT_DATE('%F', DATE_TRUNC(firsts.first_day, ISOWEEK)) AS week,
        COUNT(DISTINCT firsts.user_pseudo_id) AS users,
        COUNT(DISTINCT IF(returns.n = 1, returns.user_pseudo_id, NULL)) AS d1,
        COUNT(DISTINCT IF(returns.n = 7, returns.user_pseudo_id, NULL)) AS d7,
        COUNT(DISTINCT IF(returns.n = 30, returns.user_pseudo_id, NULL)) AS d30
      FROM firsts LEFT JOIN returns USING (user_pseudo_id)
      GROUP BY week`,
    /** Over the Crashlytics tables that exist, at least one. */
    crashes: (tables: string[]) => `
      WITH crashes AS (
        ${tables
          .map(
            (table) => `
        SELECT installation_uuid, error_type, issue_id, blame_frame.symbol AS symbol
        FROM \`${project}.${CRASHLYTICS}.${table}\`
        WHERE event_timestamp >= TIMESTAMP(@from, @timeZone)
          AND event_timestamp < TIMESTAMP(DATE_ADD(DATE(@to), INTERVAL 1 DAY), @timeZone)`,
          )
          .join("\n        UNION ALL")}
      )
      SELECT
        (SELECT COUNT(DISTINCT installation_uuid) FROM crashes WHERE error_type = 'FATAL') AS crashedUsers,
        (SELECT COUNTIF(error_type = 'NON_FATAL') FROM crashes) AS handledErrors,
        ARRAY(
          SELECT AS STRUCT COALESCE(ANY_VALUE(symbol), issue_id) AS title,
            COUNT(DISTINCT installation_uuid) AS users
          FROM crashes
          GROUP BY issue_id
          ORDER BY users DESC, title
          LIMIT 3
        ) AS topIssues`,
    /**
     * Views and purchases per arm (`@arms`), and purchases of each of
     * [plans] plans (`@plans`) as `plan_<i>`; every name is a parameter
     * ([paywallParams]).
     */
    paywallArms: (plans: number) => `
      WITH shown AS (
        SELECT event_name,
          ${param("armParam")} AS arm,
          ${param("planParam")} AS plan
        FROM ${events}
        WHERE ${inRange}
          AND event_name IN (@viewEvent, @purchaseEvent)
      )
      SELECT arm,
        COUNTIF(event_name = @viewEvent) AS views,${Array.from(
          { length: plans },
          (_, i) => `
        COUNTIF(event_name = @purchaseEvent AND plan = @plans[OFFSET(${i})]) AS plan_${i},`,
        ).join("")}
        COUNTIF(event_name = @purchaseEvent) AS purchases
      FROM shown
      WHERE arm IN UNNEST(@arms)
      GROUP BY arm`,
  };
};

/** The first and latest day with an `events_` table; null when none. */
export async function eventDays(
  bigQuery: BigQuery,
  analytics: string,
): Promise<{ first: string; last: string } | null> {
  const dataset = bigQuery.dataset(analytics);
  const [exists] = await dataset.exists();
  if (!exists) return null;
  const [tables] = await dataset.getTables();
  const days = tables
    .map((table) => DAILY_TABLE.exec(table.id ?? ""))
    .flatMap((match) => (match ? [`${match[1]}-${match[2]}-${match[3]}`] : []))
    .sort();
  return days.length === 0
    ? null
    : { first: days[0], last: days[days.length - 1] };
}

/** How many days back a revenue snapshot still stands for a day. */
const snapshotReach = 7;

/** What [warehouseSource] reads, and where. */
export interface SourceConfig {
  projectId: string;
  analytics: string;
  location: string;
  crashlyticsTables: string[];
  funnel: FunnelStep[];
  /** The zone crashes are counted in. */
  timeZone: string;
  /** The collection of RevenueCat events; none without. */
  revenueEvents?: string;
  /** The collection of daily RevenueCat snapshots, by day. */
  revenueSnapshots: string;
}

/** Runs a BigQuery query where the exports are. */
const runner =
  (bigQuery: BigQuery, location: string) =>
  async <T>(
    query: string,
    params: Record<string, unknown>,
    types?: Record<string, string[]>,
  ) => {
    const [rows] = await bigQuery.query({ query, params, types, location });
    return rows as T[];
  };

const suffixes = ({ from, to }: DayRange) => ({
  from: suffixOf(from),
  to: suffixOf(to),
});

/** The Analytics export, for the app's own queries. */
export interface Warehouse {
  /**
   * The rows of the query [build] makes of the events table and the
   * condition limiting it to [range].
   */
  rows<T>(
    range: DayRange,
    build: (events: string, inRange: string) => string,
  ): Promise<T[]>;
}

/** [Warehouse] on BigQuery. */
export function bigQueryWarehouse(
  bigQuery: BigQuery,
  config: Pick<SourceConfig, "projectId" | "analytics" | "location">,
): Warehouse {
  const run = runner(bigQuery, config.location);
  const events = eventsTable(config.projectId, config.analytics);
  return {
    rows: (range, build) => run(build(events, IN_RANGE), suffixes(range)),
  };
}

/** [ReportSource] on BigQuery and Firestore. */
export function warehouseSource(
  bigQuery: BigQuery,
  db: Firestore,
  config: SourceConfig,
): ReportSource {
  const queries = sql(config.projectId, config.analytics, config.funnel);
  const run = runner(bigQuery, config.location);
  let crashTables: Promise<string[]> | undefined;
  const existingCrashTables = () =>
    (crashTables ??= (async () => {
      const dataset = bigQuery.dataset(CRASHLYTICS);
      const exists = await Promise.all(
        config.crashlyticsTables.map(
          async (t) => (await dataset.table(t).exists())[0],
        ),
      );
      return config.crashlyticsTables.filter((_, i) => exists[i]);
    })());

  return {
    async daily(range) {
      const rows = await run<{ day: string; active: number; installs: number }>(
        queries.daily,
        suffixes(range),
      );
      return rows.map(
        (row): DayRow => ({
          day: row.day,
          active: row.active,
          new: row.installs,
        }),
      );
    },
    async activeUsers(range) {
      const [row] = await run<{ users: number }>(
        queries.activeUsers,
        suffixes(range),
      );
      return row?.users ?? 0;
    },
    async funnel(range, last, trialUids, paidUids) {
      const [row] = await run<Funnel>(
        queries.funnel,
        { ...suffixes(range), last: suffixOf(last), trialUids, paidUids },
        { trialUids: ["STRING"], paidUids: ["STRING"] },
      );
      return row;
    },
    async crashes(range) {
      const tables = await existingCrashTables();
      if (tables.length === 0) return null;
      const [row] = await run<CrashCounts>(queries.crashes(tables), {
        ...range,
        timeZone: config.timeZone,
      });
      return row;
    },
    async cohorts(weeks, last) {
      return run<CohortRow>(queries.cohorts, {
        ...suffixes(weeks),
        last: suffixOf(last),
      });
    },
    async revenueEvents() {
      if (config.revenueEvents === undefined) return [];
      const snapshot = await db
        .collection(config.revenueEvents)
        .where("type", "in", ["INITIAL_PURCHASE", "RENEWAL"])
        .get();
      return snapshot.docs.map((doc) => doc.data() as RevenueEventRow);
    },
    async mrrOn(day) {
      const snapshot = await db
        .collection(config.revenueSnapshots)
        .where(FieldPath.documentId(), ">=", addDays(day, -snapshotReach))
        .where(FieldPath.documentId(), "<=", day)
        .get();
      // Ascending on purpose: a descending id query needs an index.
      const mrr = snapshot.docs.at(-1)?.get("mrr");
      return typeof mrr === "number" ? mrr : null;
    },
    async paywallArms(range, test) {
      const { params, types } = paywallParams(test);
      const rows = await run<Record<string, number> & { arm: string }>(
        queries.paywallArms(test.plans.length),
        { ...suffixes(range), ...params },
        types,
      );
      return rows.map(
        (row): ArmRow => ({
          arm: row.arm,
          views: row.views,
          purchases: row.purchases,
          plans: Object.fromEntries(
            test.plans.map((plan, i) => [plan, row[`plan_${i}`]]),
          ),
        }),
      );
    },
  };
}
