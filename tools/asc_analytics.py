#!/usr/bin/env python3
"""Reads an app's App Store Connect analytics reports: where downloads come from.

  tools/asc_analytics.py request <app id>
  tools/asc_analytics.py reports <app id>
  tools/asc_analytics.py funnel <app id> [--days N]
  e.g. tools/asc_analytics.py funnel 1234567890 --days 14

request makes sure the app has an ONGOING analytics report request (it
creates one only when there is none) and prints its state. Apple makes
the first reports one or two days after a new request.
reports lists the reports the request offers, by category, with the
newest instance of each granularity (one call per report: minutes).
funnel reads the daily instances of the last N days (default 30, ending
yesterday) of "App Store Discovery and Engagement" and "App Downloads":
impressions, product page views (the product page and its store sheet),
first-time downloads, redownloads and their conversion rates, in total
and by source type, territory and page type (the Standard reports), and
by page title and campaign (the Detailed reports, which withhold rows
under Apple's privacy thresholds).
Needs what asc_screenshots.py needs: PyJWT and the keychain secrets
ASC_API_KEY_P8, ASC_KEY_ID and ASC_ISSUER_ID.
"""

import csv
import datetime
import gzip
import io
import sys
import urllib.error
import urllib.request

import asc_screenshots as asc

ENGAGEMENT = "App Store Discovery and Engagement"
DOWNLOADS = "App Downloads"
DIMENSIONS = ("Source Type", "Territory", "Page Type")
METRICS = ("impressions", "unique", "page views", "first-time", "redownloads")
# The app's own product page, in the App Store or as a sheet in another app;
# not its version history, privacy, media or developer pages.
PRODUCT_PAGES = {"product page", "store sheet"}
STOPPED = ("Apple stopped making reports because none were read for a long time; "
           "only a new request resumes them.")


def parse(argv):
    """(command, app id, days)."""
    args = list(argv)
    days = 30
    if "--days" in args:
        i = args.index("--days")
        if i + 1 >= len(args) or not args[i + 1].isdigit() or int(args[i + 1]) < 1:
            sys.exit(__doc__)
        days = int(args[i + 1])
        del args[i:i + 2]
    if len(args) != 2 or args[0] not in ("request", "reports", "funnel") \
            or (days != 30 and args[0] != "funnel"):
        sys.exit(__doc__)
    return args[0], args[1], days


def every(call, path):
    """Every item of a paged list."""
    items = []
    while path:
        page = call("GET", path)
        items += page["data"]
        path = page.get("links", {}).get("next")
    return items


def ongoing(call, app):
    found = every(call, f"/v1/apps/{app}/analyticsReportRequests?filter[accessType]=ONGOING")
    return found[0] if found else None


def describe(req):
    if req["attributes"].get("stoppedDueToInactivity"):
        return f"ONGOING request {req['id']}: stoppedDueToInactivity true. {STOPPED}"
    return f"ONGOING request {req['id']}: active (stoppedDueToInactivity false)"


def request(call, app, out):
    req = ongoing(call, app)
    if req is None:
        req = call("POST", "/v1/analyticsReportRequests", {"data": {
            "type": "analyticsReportRequests",
            "attributes": {"accessType": "ONGOING"},
            "relationships": {"app": {"data": {"type": "apps", "id": app}}},
        }})["data"]
        out("created; the first reports come in one or two days")
    out(describe(req))


def reports_of(call, app):
    req = ongoing(call, app)
    if req is None:
        sys.exit(f"App {app} has no ONGOING report request; run `request {app}` first.")
    return req, every(call, f"/v1/analyticsReportRequests/{req['id']}/reports?limit=200")


def reports(call, app, out):
    req, found = reports_of(call, app)
    out(describe(req))
    for category in sorted({r["attributes"]["category"] for r in found}):
        out("")
        out(category)
        for r in sorted((r for r in found if r["attributes"]["category"] == category),
                        key=lambda r: r["attributes"]["name"]):
            newest = {}
            for i in every(call, f"/v1/analyticsReports/{r['id']}/instances?limit=200"
                                 "&fields[analyticsReportInstances]=granularity,processingDate"):
                g, d = i["attributes"]["granularity"], i["attributes"]["processingDate"]
                newest[g] = max(newest.get(g, d), d)
            dates = ", ".join(f"{g.lower()} {newest[g]}" for g in ("DAILY", "WEEKLY", "MONTHLY")
                              if g in newest) or "no instances yet"
            out(f"  {r['attributes']['name'].strip()}: {dates}")


def download(url):
    # A signed URL: Apple refuses it with the API's Authorization header.
    try:
        with urllib.request.urlopen(url, timeout=120) as r:
            return r.read()
    except urllib.error.HTTPError as e:
        sys.exit(f"segment download: {e.code} {e.read().decode(errors='replace')}")
    except (urllib.error.URLError, TimeoutError) as e:
        sys.exit(f"segment download: {e}")


def read(call, fetch, report, start, end, need):
    """The report's rows dated from start on, one instance per Date: the
    latest processed one, as Apple asks (an instance repeats the days it
    completes). Stops naming the header when a column in need is missing."""
    day, dates = datetime.date.fromisoformat(start), []
    while day <= end:
        dates.append(day.isoformat())
        day += datetime.timedelta(days=1)
    instances = every(call, f"/v1/analyticsReports/{report['id']}/instances"
                            f"?filter[granularity]=DAILY&filter[processingDate]={','.join(dates)}&limit=200")
    instances.sort(key=lambda i: i["attributes"]["processingDate"])
    by_date = {}
    for instance in instances:
        rows = {}
        for segment in every(call, f"/v1/analyticsReportInstances/{instance['id']}/segments?limit=200"):
            text = gzip.decompress(fetch(segment["attributes"]["url"])).decode("utf-8-sig")
            table = csv.DictReader(io.StringIO(text), delimiter="\t")
            missing = [c for c in need if c not in (table.fieldnames or [])]
            if missing:
                sys.exit(f"{report['attributes']['name']}: no column {', '.join(missing)}; "
                         f"the header is: {', '.join(table.fieldnames or [])}")
            for row in table:
                try:
                    datetime.date.fromisoformat(row["Date"])
                except ValueError:
                    sys.exit(f"{report['attributes']['name']}: Date {row['Date']!r} is not a date")
                rows.setdefault(row["Date"], []).append(row)
        by_date.update(rows)
    return len(instances), [row for d in sorted(by_date) if d >= start for row in by_date[d]]


def count(row, column="Counts"):
    return int(row.get(column) or 0)


def tally(engagement, downloads, column):
    """{value of column, or "total": [impressions, unique, page views, first-time, redownloads]}.
    Values that differ only in case are one group (the two reports spell
    "No page" and "No Page"), named as first seen."""
    groups, names = {}, {}

    def group(row):
        value = row[column] if column else "total"
        return groups.setdefault(names.setdefault(value.casefold(), value), [0] * 5)

    for row in engagement:
        g = group(row)
        event = row["Event"].lower()
        if event == "impression":
            g[0] += count(row)
            g[1] += count(row, "Unique Counts")
        elif event == "page view" and row["Page Type"].lower() in PRODUCT_PAGES:
            g[2] += count(row)
    for row in downloads:
        g = group(row)
        kind = row["Download Type"].lower()
        if kind == "first-time download":
            g[3] += count(row)
        elif kind == "redownload":
            g[4] += count(row)
    return groups


def rate(part, whole):
    return f"{100 * part / whole:.1f}%" if whole else "-"


def table(out, title, groups, top=None):
    """Rows by first-time downloads; past top, the rest summed as "other"."""
    names = sorted((k for k in groups if any(groups[k])), key=lambda k: (-groups[k][3], -groups[k][0], k))
    if not names:
        return
    rows = [(k or "(blank)", groups[k]) for k in names[:top]]
    if top and len(names) > top:
        rows.append(("other", [sum(groups[k][i] for k in names[top:]) for i in range(5)]))
    head = [title, *METRICS, "view/impr", "first/view"]
    body = [[name] + [str(v) for v in m] + [rate(m[2], m[0]), rate(m[3], m[2])] for name, m in rows]
    widths = [max(len(r[i]) for r in [head] + body) for i in range(len(head))]
    out("")
    for r in [head] + body:
        out("  ".join(c.ljust(widths[0]) if i == 0 else c.rjust(widths[i]) for i, c in enumerate(r)))


def funnel(call, app, days, out, fetch, today):
    _, found = reports_of(call, app)
    named = {r["attributes"]["name"].strip(): r for r in found}
    end = today - datetime.timedelta(days=1)
    start = (today - datetime.timedelta(days=days)).isoformat()
    need = {
        f"{ENGAGEMENT} Standard": ["Date", "Event", "Counts", "Unique Counts", *DIMENSIONS],
        f"{DOWNLOADS} Standard": ["Date", "Download Type", "Counts", *DIMENSIONS],
        f"{ENGAGEMENT} Detailed": ["Date", "Event", "Counts", "Unique Counts", "Page Type",
                                   "Page Title", "Campaign"],
        f"{DOWNLOADS} Detailed": ["Date", "Download Type", "Counts", "Page Title", "Campaign"],
    }
    out(f"App {app}, {start} to {end.isoformat()} ({days} days)")
    rows = {}
    for name, columns in need.items():
        if name not in named:
            sys.exit(f"The request offers no report named {name!r}.")
        n, rows[name] = read(call, fetch, named[name], start, today, columns)
        if not n:
            out(f"{name}: no daily instances for the period yet.")
    if not any(rows.values()):
        out("No rows to count.")
        return
    std = rows[f"{ENGAGEMENT} Standard"], rows[f"{DOWNLOADS} Standard"]
    det = rows[f"{ENGAGEMENT} Detailed"], rows[f"{DOWNLOADS} Detailed"]
    seen = {r["Date"] for r in std[0] + std[1]}
    day = datetime.date.fromisoformat(start)
    absent = []
    while day <= end:
        if day.isoformat() not in seen:
            absent.append(day.isoformat())
        day += datetime.timedelta(days=1)
    if absent:
        out(f"Days with no Standard rows (none delivered yet, or nothing happened): {', '.join(absent)}")
    out("Apple completes a day within two to three days: the newest days may still grow.")
    out("unique is summed over rows and days: a person in two rows counts twice. "
        "page views are of the product page and its store sheet only.")
    table(out, "total", tally(*std, None))
    for column in DIMENSIONS:
        table(out, column, tally(*std, column), top=10 if column == "Territory" else None)
    out("")
    out("From the Detailed reports: Apple withholds rows under its privacy thresholds "
        "and adds noise, so small numbers read low.")
    table(out, "Page Title", tally(*det, "Page Title"))
    table(out, "Campaign", tally(*([r for r in part if r["Campaign"]] for part in det), "Campaign"))


def run(call, argv, out=print, fetch=download, today=None):
    command, app, days = parse(argv)
    if command == "request":
        request(call, app, out)
    elif command == "reports":
        reports(call, app, out)
    else:
        funnel(call, app, days, out, fetch, today or datetime.datetime.now(datetime.timezone.utc).date())


def main():
    parse(sys.argv[1:])
    asc.TOKEN = asc.token()
    run(asc.call, sys.argv[1:])


if __name__ == "__main__":
    main()
