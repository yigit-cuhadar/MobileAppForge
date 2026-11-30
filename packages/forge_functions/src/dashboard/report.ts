import {
  DayRange,
  addDays,
  dayAt,
  daysOf,
  endingAt,
  lengthOf,
  mondayOf,
  previousOf,
} from "./dates";

/** Active and new users of one day. */
export interface DayRow {
  day: string;
  active: number;
  new: number;
}

/**
 * A step of the install funnel: a new user reached it when they logged
 * [event] by the latest day. [field] names its count in [Funnel]; with a
 * [tile], the report also shows the share of installs that reached it.
 */
export interface FunnelStep {
  field: string;
  event: string;
  tile?: string;
}

/**
 * The users who first opened the app in a range, and how many of them
 * reached each step ([FunnelStep.field]), started a trial and paid by the
 * latest day.
 */
export interface Funnel {
  [step: string]: number;
  installed: number;
  trialStarted: number;
  paid: number;
}

/**
 * A paywall A/B test read from Analytics: [viewEvent] and [purchaseEvent]
 * carry the arm in [armParam]; a purchase carries its plan in
 * [planParam]. [arms] are the arm codes, in the order shown; purchases
 * of each of [plans] are counted apart too.
 */
export interface PaywallTest {
  viewEvent: string;
  purchaseEvent: string;
  armParam: string;
  planParam: string;
  arms: string[];
  plans: string[];
}

/** How often an arm's events fired in a range; [plans] by plan code. */
export interface ArmRow {
  arm: string;
  views: number;
  purchases: number;
  plans: { [plan: string]: number };
}

/** An arm of the report's paywall test. */
export interface PaywallArm extends ArmRow {
  /** Purchases per view; null without views. */
  conversion: number | null;
}

export interface Issue {
  title: string;
  users: number;
}

/** Crashlytics in a range; users are installations, as Crashlytics counts. */
export interface CrashCounts {
  crashedUsers: number;
  handledErrors: number;
  topIssues: Issue[];
}

/** A weekly install cohort, with how many were active on day 1, 7 and 30. */
export interface CohortRow {
  week: string;
  users: number;
  d1: number;
  d7: number;
  d30: number;
}

/** `revenueEvents/{id}` as far as the reports read it. */
export interface RevenueEventRow {
  type: string;
  periodType: string | null;
  isTrialConversion?: boolean;
  appUserId: string | null;
  environment: string | null;
  atMillis: number;
}

/** Where the numbers come from: BigQuery and Firestore in production. */
export interface ReportSource {
  daily(range: DayRange): Promise<DayRow[]>;
  activeUsers(range: DayRange): Promise<number>;
  /**
   * The funnel of [range]'s new users, followed up to [last]. A user
   * started a trial or paid when their Analytics user id is among
   * [trialUids] or [paidUids].
   */
  funnel(
    range: DayRange,
    last: string,
    trialUids: string[],
    paidUids: string[],
  ): Promise<Funnel>;
  /** Null when there is no Crashlytics table. */
  crashes(range: DayRange): Promise<CrashCounts | null>;
  /** Cohorts of the weeks in [weeks], followed up to [last]. */
  cohorts(weeks: DayRange, last: string): Promise<CohortRow[]>;
  /** The INITIAL_PURCHASE and RENEWAL events received. */
  revenueEvents(): Promise<RevenueEventRow[]>;
  /** MRR of the latest revenue snapshot in the week up to [day], else null. */
  mrrOn(day: string): Promise<number | null>;
  /** The arms of [test] that fired in [range]; an arm without events may be missing. */
  paywallArms(range: DayRange, test: PaywallTest): Promise<ArmRow[]>;
}

/** What the reports need to know about the project and its data. */
export interface ReportContext {
  /** The first and the latest day with an `events_` table. */
  first: string;
  last: string;
  /** RevenueCat environments that count (sandbox only on dev). */
  environments: string[];
  /** The zone revenue event times are turned into days in. */
  timeZone: string;
  /** The funnel's steps, in order. */
  funnel: FunnelStep[];
  /** The paywall test whose arms a report counts; none without. */
  paywallTest?: PaywallTest;
}

export interface Tile {
  value: number | null;
  /** The same over the equally long range before; null when unknown. */
  previous: number | null;
}

/** What a report measured of one range, for the app's metrics. */
export interface Measured<M> {
  /** Users active in the range. */
  active: number;
  funnel: Funnel;
  /** The app's own numbers ([ReportMetrics.measure]). */
  app: M;
}

/** The app's part of a report. */
export interface AppReport {
  /** Placed after the funnel's tiles. */
  tiles: { [name: string]: Tile };
  /** Placed after the funnel. */
  sections: { [name: string]: unknown };
}

/** The app's own metrics, added to every report. */
export interface ReportMetrics<M> {
  /** The app's numbers of a range, alike for the range and the one before. */
  measure(range: DayRange): Promise<M>;
  /**
   * The app's tiles and sections of [range]; [before] is the range before,
   * null when it is not known.
   */
  report(
    range: DayRange,
    now: Measured<M>,
    before: Measured<M> | null,
  ): Promise<AppReport>;
}

/** A report: the tiles and sections below and the app's ([AppReport]). */
export interface Report {
  [section: string]: unknown;
  status: "ok";
  from: string;
  to: string;
  tiles: { [name: string]: Tile };
  growth: DayRow[];
  funnel: Funnel;
  /** With a [ReportContext.paywallTest]: its arms in the range alone. */
  paywallTest?: { arms: PaywallArm[] };
  quality: {
    crashFreeUsers: number | null;
    handledErrors: number | null;
    topIssues: Issue[] | null;
  };
}

export interface Retention {
  status: "ok";
  cohorts: {
    week: string;
    users: number;
    d1: number | null;
    d7: number | null;
    d30: number | null;
  }[];
}

/** How many weekly cohorts Retention shows. */
export const COHORT_WEEKS = 8;

/** [part] of [whole], null when [whole] is none. */
export const share = (part: number, whole: number) =>
  whole === 0 ? null : part / whole;

const isTrialStart = (event: RevenueEventRow) =>
  event.type === "INITIAL_PURCHASE" && event.periodType === "TRIAL";

const isPaid = (event: RevenueEventRow) =>
  (event.type === "INITIAL_PURCHASE" && event.periodType === "NORMAL") ||
  (event.type === "RENEWAL" && event.isTrialConversion === true);

const uidsOf = (events: RevenueEventRow[]) => [
  ...new Set(events.flatMap((e) => (e.appUserId ? [e.appUserId] : []))),
];

/**
 * Every metric of [range], the app's [metrics] among them: tiles against
 * the range before, and sections.
 */
export async function buildReport<M>(
  source: ReportSource,
  range: DayRange,
  context: ReportContext,
  metrics: ReportMetrics<M>,
): Promise<Report> {
  const previous = previousOf(range);
  // Before the export started nothing is known, not zero.
  const known = previous.from >= context.first;
  const month = endingAt(range.to, 30);
  const monthBefore = previousOf(month);
  const events = (await source.revenueEvents()).filter(
    (e) =>
      e.environment !== null && context.environments.includes(e.environment),
  );
  const trials = events.filter(isTrialStart);
  const trialUids = uidsOf(trials);
  const paidUids = uidsOf(events.filter(isPaid));
  const trialStartsIn = ({ from, to }: DayRange) =>
    trials.filter((e) => {
      const day = dayAt(e.atMillis, context.timeZone);
      return day >= from && day <= to;
    }).length;

  /** Range-bound numbers, fetched alike for [range] and the one before. */
  const measure = async (r: DayRange) => {
    const [daily, active, app, funnel, crashes] = await Promise.all([
      source.daily(r),
      source.activeUsers(r),
      metrics.measure(r),
      source.funnel(r, context.last, trialUids, paidUids),
      source.crashes(r),
    ]);
    const byDay = new Map(daily.map((row) => [row.day, row]));
    const growth = daysOf(r).map(
      (day) => byDay.get(day) ?? { day, active: 0, new: 0 },
    );
    const crashFree =
      crashes === null || active === 0
        ? null
        : Math.max(0, 1 - crashes.crashedUsers / active);
    return {
      growth,
      dailyActive: growth.reduce((sum, d) => sum + d.active, 0) / lengthOf(r),
      newUsers: growth.reduce((sum, d) => sum + d.new, 0),
      active,
      app,
      funnel,
      crashes,
      crashFree,
    };
  };

  const test = context.paywallTest;
  const [now, before, mau, mauBefore, mrr, mrrBefore, armRows] =
    await Promise.all([
      measure(range),
      known ? measure(previous) : null,
      source.activeUsers(month),
      monthBefore.from >= context.first
        ? source.activeUsers(monthBefore)
        : null,
      // A snapshot is taken the morning after the day it describes.
      source.mrrOn(addDays(range.to, 1)),
      source.mrrOn(addDays(previous.to, 1)),
      test ? source.paywallArms(range, test) : null,
    ]);

  const tile = (
    of: (m: Awaited<ReturnType<typeof measure>>) => number | null,
  ): Tile => ({
    value: of(now),
    previous: before === null ? null : of(before),
  });
  const app = await metrics.report(range, now, before);

  return {
    status: "ok",
    from: range.from,
    to: range.to,
    tiles: {
      dailyActiveUsers: tile((m) => m.dailyActive),
      monthlyActiveUsers: { value: mau, previous: mauBefore },
      newUsers: tile((m) => m.newUsers),
      ...Object.fromEntries(
        context.funnel.flatMap(({ field, tile: name }) =>
          name === undefined
            ? []
            : [
                [
                  name,
                  tile((m) => share(m.funnel[field], m.funnel.installed)),
                ],
              ],
        ),
      ),
      ...app.tiles,
      trialStarts: {
        value: trialStartsIn(range),
        previous: known ? trialStartsIn(previous) : null,
      },
      paidConversion: tile((m) => share(m.funnel.paid, m.funnel.installed)),
      mrr: { value: mrr, previous: mrrBefore },
      crashFreeUsers: tile((m) => m.crashFree),
    },
    growth: now.growth,
    funnel: now.funnel,
    ...app.sections,
    ...(test && armRows
      ? { paywallTest: { arms: paywallArms(test, armRows) } }
      : {}),
    quality: {
      crashFreeUsers: now.crashFree,
      handledErrors: now.crashes?.handledErrors ?? null,
      topIssues: now.crashes?.topIssues ?? null,
    },
  };
}

/** Every arm of [test] in its order, zero where [rows] have none. */
const paywallArms = (test: PaywallTest, rows: ArmRow[]): PaywallArm[] =>
  test.arms.map((arm) => {
    const row = rows.find((r) => r.arm === arm);
    const views = row?.views ?? 0;
    const purchases = row?.purchases ?? 0;
    return {
      arm,
      views,
      purchases,
      conversion: share(purchases, views),
      plans: Object.fromEntries(
        test.plans.map((plan) => [plan, row?.plans[plan] ?? 0]),
      ),
    };
  });

/**
 * The last [COHORT_WEEKS] complete install weeks up to [last]; a day-N
 * share is null until day N has passed for the week's last installs.
 */
export async function buildRetention(
  source: ReportSource,
  last: string,
): Promise<Retention> {
  const monday = mondayOf(last);
  const lastWeek = addDays(monday, 6) === last ? monday : addDays(monday, -7);
  const weeks = {
    from: addDays(lastWeek, -7 * (COHORT_WEEKS - 1)),
    to: addDays(lastWeek, 6),
  };
  const rows = new Map(
    (await source.cohorts(weeks, last)).map((row) => [row.week, row]),
  );
  return {
    status: "ok",
    cohorts: Array.from({ length: COHORT_WEEKS }, (_, i) => {
      const week = addDays(weeks.from, 7 * i);
      const row = rows.get(week) ?? { week, users: 0, d1: 0, d7: 0, d30: 0 };
      const at = (n: number, count: number) =>
        addDays(week, 6 + n) > last ? null : share(count, row.users);
      return {
        week,
        users: row.users,
        d1: at(1, row.d1),
        d7: at(7, row.d7),
        d30: at(30, row.d30),
      };
    }),
  };
}
