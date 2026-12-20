import datetime
import gzip
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import asc_analytics as tool  # noqa: E402

TODAY = datetime.date(2026, 3, 11)
ENG_STD = ["Date", "App Name", "App Apple Identifier", "Event", "Page Type", "Source Type",
           "Engagement Type", "Device", "Platform Version", "Territory", "Counts", "Unique Counts"]
DL_STD = ["Date", "App Name", "App Apple Identifier", "Download Type", "App Version", "Device",
          "Platform Version", "Source Type", "Page Type", "Pre-Order", "Territory", "Counts"]
ENG_DET = ENG_STD[:6] + ["Page Title", "Source Info", "Campaign"] + ENG_STD[6:]
DL_DET = DL_STD[:8] + ["Source Info", "Campaign", "Page Type", "Page Title", "Pre-Order",
                       "Territory", "Counts"]


class FakeApi:
    """Answers GETs from a path table (prefix match, longest first) and records writes."""

    def __init__(self, gets):
        self.gets = gets
        self.writes = []

    def __call__(self, method, path, body=None):
        if method == "GET":
            for prefix in sorted(self.gets, key=len, reverse=True):
                if path.startswith(prefix):
                    return {"data": self.gets[prefix]}
            raise AssertionError("unexpected GET " + path)
        self.writes.append((method, path, body))
        return {"data": {"id": "new", "attributes": {"accessType": "ONGOING",
                                                     "stoppedDueToInactivity": False}}}


def tsv(header, rows):
    """A gzip segment; rows give only the columns they name."""
    lines = ["\t".join(header)] + ["\t".join(str(r.get(c, "")) for c in header) for r in rows]
    return gzip.compress(("\n".join(lines) + "\n").encode())


REQUEST = {"/v1/apps/1/analyticsReportRequests": [
    {"id": "req", "attributes": {"accessType": "ONGOING", "stoppedDueToInactivity": False}}]}
NAMES = {"e": "App Store Discovery and Engagement Standard", "d": "App Downloads Standard",
         "ed": "App Store Discovery and Engagement Detailed", "dd": "App Downloads Detailed"}


def api_with(segments):
    """segments: {report key: [(processing date, gzip bytes), ...]}; returns (api, fetch)."""
    gets = dict(REQUEST)
    gets["/v1/analyticsReportRequests/req/reports"] = [
        {"id": key, "attributes": {"name": name, "category": "X"}} for key, name in NAMES.items()]
    files = {}
    for key in NAMES:
        instances = []
        for n, (day, blob) in enumerate(segments.get(key, [])):
            iid = f"{key}-i{n}"
            instances.append({"id": iid, "attributes": {"granularity": "DAILY", "processingDate": day}})
            gets[f"/v1/analyticsReportInstances/{iid}/segments"] = [{"attributes": {"url": iid}}]
            files[iid] = blob
        gets[f"/v1/analyticsReports/{key}/instances"] = instances
    return FakeApi(gets), files.__getitem__


def funnel(segments, days="10"):
    api, fetch = api_with(segments)
    lines = []
    tool.run(api, ["funnel", "1", "--days", days], out=lines.append, fetch=fetch, today=TODAY)
    return lines


def row_of(lines, title, name):
    start = lines.index(next(line for line in lines if line.startswith(title + " ")))
    for line in lines[start + 1:]:
        if not line:
            break
        cells = re.split(r"\s{2,}", line.strip())
        if cells[0] == name:
            return cells[1:]
    raise AssertionError(f"no row {name} under {title}")


class ParseTest(unittest.TestCase):
    def test_commands(self):
        self.assertEqual(tool.parse(["request", "1"]), ("request", "1", 30))
        self.assertEqual(tool.parse(["funnel", "1", "--days", "7"]), ("funnel", "1", 7))

    def test_bad_usage(self):
        for argv in (["funnel"], ["drop", "1"], ["funnel", "1", "--days", "x"],
                     ["reports", "1", "--days", "7"]):
            with self.assertRaises(SystemExit):
                tool.parse(argv)


class RequestTest(unittest.TestCase):
    def test_existing_request_is_only_read(self):
        api, lines = FakeApi(REQUEST), []
        tool.run(api, ["request", "1"], out=lines.append)
        self.assertEqual(api.writes, [])
        self.assertEqual(lines, ["ONGOING request req: active (stoppedDueToInactivity false)"])

    def test_creates_one_when_none(self):
        api, lines = FakeApi({"/v1/apps/1/analyticsReportRequests": []}), []
        tool.run(api, ["request", "1"], out=lines.append)
        self.assertEqual(len(api.writes), 1)
        method, path, body = api.writes[0]
        self.assertEqual((method, path), ("POST", "/v1/analyticsReportRequests"))
        self.assertEqual(body["data"]["attributes"], {"accessType": "ONGOING"})
        self.assertEqual(body["data"]["relationships"]["app"]["data"]["id"], "1")

    def test_stopped_request_says_what_it_means(self):
        api = FakeApi({"/v1/apps/1/analyticsReportRequests": [
            {"id": "req", "attributes": {"accessType": "ONGOING", "stoppedDueToInactivity": True}}]})
        lines = []
        tool.run(api, ["request", "1"], out=lines.append)
        self.assertIn("stoppedDueToInactivity true", lines[0])
        self.assertIn("new request", lines[0])
        self.assertEqual(api.writes, [])


class ReportsTest(unittest.TestCase):
    def test_grouped_with_newest_instance_per_granularity(self):
        gets = dict(REQUEST)
        gets["/v1/analyticsReportRequests/req/reports"] = [
            {"id": "a", "attributes": {"name": "App Downloads Standard", "category": "COMMERCE"}},
            {"id": "b", "attributes": {"name": "App Crashes", "category": "APP_USAGE"}},
        ]
        gets["/v1/analyticsReports/a/instances"] = [
            {"attributes": {"granularity": "DAILY", "processingDate": "2026-03-09"}},
            {"attributes": {"granularity": "DAILY", "processingDate": "2026-03-10"}},
            {"attributes": {"granularity": "WEEKLY", "processingDate": "2026-03-06"}},
        ]
        gets["/v1/analyticsReports/b/instances"] = []
        lines = []
        tool.run(FakeApi(gets), ["reports", "1"], out=lines.append)
        self.assertEqual(lines[1:], ["", "APP_USAGE", "  App Crashes: no instances yet",
                                     "", "COMMERCE",
                                     "  App Downloads Standard: daily 2026-03-10, weekly 2026-03-06"])

    def test_no_request_stops(self):
        with self.assertRaises(SystemExit):
            tool.run(FakeApi({"/v1/apps/1/analyticsReportRequests": []}), ["reports", "1"])


class FunnelTest(unittest.TestCase):
    def test_no_instances_says_so(self):
        lines = funnel({})
        self.assertEqual(sum("no daily instances for the period yet" in line for line in lines), 4)
        self.assertEqual(lines[-1], "No rows to count.")

    def test_totals_sources_and_rates(self):
        eng = tsv(ENG_STD, [
            {"Date": "2026-03-09", "Event": "Impression", "Source Type": "App Store search",
             "Territory": "US", "Page Type": "No page", "Counts": 100, "Unique Counts": 80},
            {"Date": "2026-03-09", "Event": "Page view", "Source Type": "App Store search",
             "Territory": "US", "Page Type": "Product page", "Counts": 20, "Unique Counts": 18},
            {"Date": "2026-03-09", "Event": "Page view", "Source Type": "Web referrer",
             "Territory": "DE", "Page Type": "Product page", "Counts": 10, "Unique Counts": 10},
            {"Date": "2026-03-09", "Event": "Tap", "Source Type": "Web referrer",
             "Territory": "DE", "Page Type": "Product page", "Counts": 99, "Unique Counts": 99},
        ])
        dl = tsv(DL_STD, [
            {"Date": "2026-03-09", "Download Type": "First-time download",
             "Source Type": "App Store search", "Territory": "US", "Page Type": "Product page",
             "Counts": 5},
            {"Date": "2026-03-09", "Download Type": "Redownload", "Source Type": "Web referrer",
             "Territory": "DE", "Page Type": "Product page", "Counts": 2},
            {"Date": "2026-03-09", "Download Type": "Auto-update", "Source Type": "Web referrer",
             "Territory": "DE", "Page Type": "Product page", "Counts": 50},
        ])
        lines = funnel({"e": [("2026-03-10", eng)], "d": [("2026-03-10", dl)]})
        self.assertEqual(row_of(lines, "total", "total"),
                         ["100", "80", "30", "5", "2", "30.0%", "16.7%"])
        self.assertEqual(row_of(lines, "Source Type", "App Store search"),
                         ["100", "80", "20", "5", "0", "20.0%", "25.0%"])
        self.assertEqual(row_of(lines, "Source Type", "Web referrer"),
                         ["0", "0", "10", "0", "2", "-", "0.0%"])
        self.assertTrue(any("2026-03-01" in line and "no Standard rows" in line for line in lines))
        self.assertTrue(any("withholds rows" in line for line in lines))

    def test_latest_instance_wins_for_a_date(self):
        dl = lambda n: tsv(DL_STD, [{"Date": "2026-03-08", "Download Type": "First-time download",
                                     "Source Type": "App referrer", "Territory": "US",
                                     "Page Type": "No page", "Counts": n}])
        lines = funnel({"d": [("2026-03-10", dl(7)), ("2026-03-09", dl(3))]})
        self.assertEqual(row_of(lines, "total", "total")[2], "7")

    def test_territory_top_ten_then_other(self):
        rows = [{"Date": "2026-03-09", "Download Type": "First-time download", "Source Type": "x",
                 "Page Type": "No page", "Territory": f"T{n:02}", "Counts": 100 - n} for n in range(12)]
        lines = funnel({"d": [("2026-03-10", tsv(DL_STD, rows))]})
        start = next(i for i, line in enumerate(lines) if line.startswith("Territory "))
        names = [line.split()[0] for line in lines[start + 1:start + 12]]
        self.assertEqual(names, [f"T{n:02}" for n in range(10)] + ["other"])
        self.assertEqual(row_of(lines, "Territory", "other")[2], str(90 + 89))

    def test_product_pages_and_campaigns_from_detailed(self):
        eng = tsv(ENG_DET, [
            {"Date": "2026-03-09", "Event": "Page view", "Page Title": "Default Product Page",
             "Counts": 30},
            {"Date": "2026-03-09", "Event": "Page view", "Page Title": "Smart alarm",
             "Campaign": "spring", "Counts": 12},
        ])
        dl = tsv(DL_DET, [
            {"Date": "2026-03-09", "Download Type": "First-time download",
             "Page Title": "Smart alarm", "Campaign": "spring", "Counts": 6},
        ])
        lines = funnel({"ed": [("2026-03-10", eng)], "dd": [("2026-03-10", dl)]})
        self.assertEqual(row_of(lines, "Page Title", "Smart alarm")[1:3], ["12", "6"])
        self.assertEqual(row_of(lines, "Page Title", "Default Product Page")[1:3], ["30", "0"])
        self.assertEqual(row_of(lines, "Campaign", "spring")[1:3], ["12", "6"])

    def test_missing_column_fails_naming_the_header(self):
        bad = tsv(["Date", "Download Type", "Counts"], [])
        with self.assertRaises(SystemExit) as stop:
            funnel({"d": [("2026-03-10", bad)]})
        self.assertIn("no column Source Type, Territory, Page Type", str(stop.exception))
        self.assertIn("the header is: Date, Download Type, Counts", str(stop.exception))

    def test_old_instances_are_not_read(self):
        old = tsv(DL_STD, [{"Date": "2026-01-01", "Download Type": "First-time download", "Counts": 9}])
        lines = funnel({"d": [("2026-01-02", old)]})
        self.assertIn("App Downloads Standard: no daily instances for the period yet.", lines)


if __name__ == "__main__":
    unittest.main()
