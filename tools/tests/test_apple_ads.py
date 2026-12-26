import contextlib
import io
import json
import os
import sys
import unittest
import urllib.error
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import apple_ads as tool  # noqa: E402

REPORTS = "/v1/reports/apps/"


def usd(amount):
    return {"amount": amount, "currency": "USD"}


def campaign(number, **metrics):
    return {"metadata": {"id": number, "name": f"Campaign {number}", "status": "ENABLED",
                         "displayStatus": "ON_HOLD", "systemStatusReasons": ["SCHEDULE_PENDING"],
                         "systemStatusLimitingReasons": [], "startTime": "2026-03-01T00:00:00.000",
                         "dailyBudget": {"value": usd("5")}},
            "totalMetrics": metrics}


KEYWORD = {"metadata": {"text": "plain word", "bid": usd("1"), "displayStatus": "RUNNING"},
           "totalMetrics": {"localSpend": usd("0"), "tapInstalls": 0}}
# The shape in Apple's documentation, with a metric left out.
TERM = {"metadata": {"searchTermText": "plain word app", "keyword": {"text": "plain word"}},
        "totalMetrics": {"localSpend": usd("0.20"), "impressions": 9, "taps": 1}}


class Case(unittest.TestCase):
    def run_tool(self, answers, *argv):
        """Runs the tool on {(method, path): result, or an error's (status,
        body)}; gives (exit code or message, output, [(method, path, body)])."""
        sent = []

        def urlopen(req, timeout):
            path = req.full_url.removeprefix(tool.API)
            body = json.loads(req.data) if req.data else None
            sent.append((req.get_method(), path, body))
            self.assertEqual(req.get_header("X-ap-context"), "adAccountId=77")
            answer = answers[(req.get_method(), path)]
            if isinstance(answer, tuple):
                raise urllib.error.HTTPError(req.full_url, answer[0], "", {}, io.BytesIO(answer[1]))
            if isinstance(answer, list):
                offset = body["pagination"]["offset"]
                rows = answer[offset:offset + tool.PAGE_SIZE]
                answer = {"result": {"rows": rows} if rows else {}, "pagination": {"totalCount": len(answer)}}
            return io.BytesIO(b"" if answer is None else json.dumps(answer).encode())

        out, code = io.StringIO(), 0
        with mock.patch("urllib.request.urlopen", urlopen), mock.patch.object(tool, "token", lambda: "t"), \
                mock.patch.object(tool, "secret", lambda name: "77"), contextlib.redirect_stdout(out):
            try:
                tool.main(list(argv))
            except SystemExit as stop:
                code = stop.code
        return code, out.getvalue(), sent


class Report(Case):
    answers = {
        ("POST", REPORTS + "campaigns/query"): [
            campaign(1, localSpend=usd("0.10"), impressions=40, taps=2, tapInstalls=1, totalInstalls=3,
                     cpt=usd("0.05"), tapInstallCPI=usd("0.10")),
            campaign(2, localSpend=usd("0.20"), taps=1, cpt=usd("0.20"), tapInstallCPI=usd("0")),
            campaign(3, localSpend=usd("0"), tapInstalls=0, cpt=usd("0"))],
        ("POST", REPORTS + "keywords/query"): [KEYWORD],
        ("POST", REPORTS + "searchterms/query"): [TERM],
    }

    def test_prints_rows_with_missing_metrics_as_zero_and_the_total(self):
        code, out, sent = self.run_tool(self.answers, "report", "2026-03-01", "2026-03-02")
        self.assertEqual(code, 0)
        self.assertIn("spend 0.10 USD, impressions 40, taps 2, tap installs 1, total installs 3, "
                      "average CPT 0.05 USD, cost per tap install 0.10 USD\n", out)
        self.assertIn("spend 0 USD, impressions 0, taps 0, tap installs 0, total installs 0, "
                      "average CPT -, cost per tap install -\n", out)
        self.assertIn("plain word: max bid 1 USD, RUNNING, spend 0 USD, impressions 0, taps 0, tap installs 0\n", out)
        self.assertIn("plain word app (keyword plain word): spend 0.20 USD, impressions 9, taps 1, tap installs 0\n", out)
        self.assertEqual(out.splitlines()[-1], "total: spend 0.30 USD, taps 3, tap installs 1")
        for _, path, body in sent:
            self.assertEqual("options" in body, "searchterms" not in path)

    def test_only_the_named_campaigns_are_read_and_totalled(self):
        code, out, sent = self.run_tool(self.answers, "report", "2026-03-01", "2026-03-02", "2")
        self.assertEqual(code, 0)
        self.assertNotIn("Campaign 1", out)
        self.assertEqual(out.splitlines()[-1], "total: spend 0.20 USD, taps 1, tap installs 0")
        self.assertEqual([b["filters"][0]["value"] for _, _, b in sent[1:]], [2, 2])

    def test_an_unknown_campaign_stops(self):
        code, _, _ = self.run_tool(self.answers, "report", "2026-03-01", "2026-03-02", "9")
        self.assertIn("9", code)

    def test_reads_every_page(self):
        with mock.patch.object(tool, "PAGE_SIZE", 2):
            _, out, _ = self.run_tool(self.answers, "report", "2026-03-01", "2026-03-02")
        self.assertIn("Campaign 3", out)

    def test_an_api_error_shows_status_and_body_and_fails(self):
        code, _, _ = self.run_tool({("POST", REPORTS + "campaigns/query"): (403, b'{"message": "no access"}')},
                                   "report", "2026-03-01", "2026-03-02")
        self.assertIn('403 {"message": "no access"}', code)


class Status(Case):
    def test_sets_only_the_status_and_reads_it_back(self):
        for command, status in (("pause", "PAUSED"), ("resume", "ENABLED")):
            code, out, sent = self.run_tool({("PUT", "/v1/campaigns/1"): None,
                                             ("GET", "/v1/campaigns/1"): {"result": {"status": status}}},
                                            command, "1")
            self.assertEqual(code, 0)
            self.assertEqual(out, f"campaign 1: {status}\n")
            self.assertEqual(sent, [("PUT", "/v1/campaigns/1", {"status": status}), ("GET", "/v1/campaigns/1", None)])

    def test_fails_when_the_status_read_back_is_another(self):
        code, out, _ = self.run_tool({("PUT", "/v1/campaigns/1"): None,
                                      ("GET", "/v1/campaigns/1"): {"result": {"status": "ENABLED"}}}, "pause", "1")
        self.assertIn("Asked for PAUSED", code)
        self.assertIn("ENABLED", out)


if __name__ == "__main__":
    unittest.main()
