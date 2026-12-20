import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import asc_pages as tool  # noqa: E402

LOC = "/v1/appCustomProductPageLocalizations"
POOL = "/v1/apps/1/searchKeywords?filter[platform]=IOS&filter[locale]="


class FakeApi:
    """Answers GETs from a path table and records every other call."""

    def __init__(self, gets):
        self.gets = gets
        self.writes = []

    def __call__(self, method, path, body=None):
        if method == "GET":
            for prefix, answer in self.gets.items():
                if path.startswith(prefix):
                    return {"data": answer}
            raise AssertionError("unexpected GET " + path)
        self.writes.append((method, path, body))
        if path == "/v1/appCustomProductPages":
            return {"data": {"id": "new"}}
        if path == LOC:
            return {"data": {"id": "loc-" + body["data"]["attributes"]["locale"]}}
        return None


def loc(locale, text, assigned=()):
    return {"id": "loc-" + locale, "attributes": {"locale": locale, "promotionalText": text},
            "relationships": {"searchKeywords": {"data": [{"type": "appKeywords", "id": k} for k in assigned]}}}


def version(state, number="1"):
    return {"id": "v" + number, "attributes": {"version": number, "state": state}}


def terms(body):
    return [k["id"] for k in body["data"]]


class Case(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.lines = []

    def tearDown(self):
        self.dir.cleanup()

    def run_tool(self, api, pages, *args):
        path = os.path.join(self.dir.name, "pages.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"pages": pages}, f)
        flags = [a for a in args if a == "--dry-run"]
        tool.run(api, flags + ["1", path] + [a for a in args if a != "--dry-run"], out=self.lines.append)


class ParseTest(unittest.TestCase):
    def test_usage(self):
        self.assertEqual(tool.parse(["1", "p.json"]), (False, "1", "p.json", []))
        self.assertEqual(tool.parse(["--dry-run", "1", "p.json", "Gym log", "Home"]),
                         (True, "1", "p.json", ["Gym log", "Home"]))

    def test_too_few_or_unknown_flag(self):
        for argv in (["1"], ["--dry-run", "1"], ["--page", "1", "p.json"]):
            with self.assertRaises(SystemExit):
                tool.parse(argv)


class LoadTest(Case):
    def stops(self, pages, *names):
        with self.assertRaises(SystemExit) as stop:
            self.run_tool(FakeApi({}), pages, *names)
        return str(stop.exception)

    def test_stops_on_a_name_the_json_lacks(self):
        self.assertIn("Home", self.stops([{"name": "Gym log", "promotionalText": {}}], "Home"))

    def test_stops_on_a_long_text(self):
        self.assertIn("171", self.stops([{"name": "Gym log", "promotionalText": {"en-US": "x" * 171}}]))

    def test_stops_on_a_term_on_two_pages(self):
        pages = [{"name": n, "promotionalText": {}, "keywords": {"en-US": ["log"]}} for n in ("A", "B")]
        self.assertIn("'log' is on two pages", self.stops(pages))

    def test_the_same_term_in_two_locales_is_fine(self):
        pages = [{"name": "A", "promotionalText": {}, "keywords": {"en-US": ["log"]}},
                 {"name": "B", "promotionalText": {}, "keywords": {"en-GB": ["log"]}}]
        self.assertEqual([p["name"] for p in tool.load(self.write(pages), ["B"])], ["B"])

    def write(self, pages):
        path = os.path.join(self.dir.name, "p.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"pages": pages}, f)
        return path


class NewPageTest(Case):
    PAGE = {"name": "Home", "promotionalText": {"en-US": "Train at home", "de-DE": "Zu Hause"},
            "keywords": {"en-US": ["home", "dumbbell"], "de-DE": ["hantel"]}}

    def api(self):
        return FakeApi({
            "/v1/apps/1/appCustomProductPages": [{"id": "p1", "attributes": {"name": "Gym log"}}],
            "/v1/appCustomProductPages/new/appCustomProductPageVersions": [version("PREPARE_FOR_SUBMISSION")],
            "/v1/appCustomProductPageVersions/v1/appCustomProductPageLocalizations": [loc("en-US", "Train at home")],
            POOL + "en-US": [{"id": "home"}, {"id": "log"}],
            POOL + "de-DE": [],
        })

    def test_dry_run_writes_nothing(self):
        api = self.api()
        self.run_tool(api, [self.PAGE], "--dry-run")
        self.assertEqual(api.writes, [])
        self.assertIn("page 'Home': would be created with 2 localizations", self.lines)
        self.assertIn("  Home en-US keywords: + home", self.lines)

    def test_creates_the_page_its_localizations_and_the_keywords_apple_takes(self):
        api = self.api()
        self.run_tool(api, [self.PAGE])
        create, german, keywords = api.writes
        self.assertEqual(create[:2], ("POST", "/v1/appCustomProductPages"))
        self.assertEqual(create[2]["data"]["attributes"], {"name": "Home"})
        self.assertEqual(create[2]["data"]["relationships"]["app"]["data"], {"type": "apps", "id": "1"})
        made_version, made_loc = create[2]["included"]
        self.assertEqual(create[2]["data"]["relationships"]["appCustomProductPageVersions"]["data"][0]["id"],
                         made_version["id"])
        self.assertEqual(made_version["relationships"]["appCustomProductPageLocalizations"]["data"][0]["id"],
                         made_loc["id"])
        self.assertEqual(made_loc["attributes"], {"locale": "en-US", "promotionalText": "Train at home"})
        self.assertEqual(german[:2], ("POST", LOC))
        self.assertEqual(german[2]["data"]["attributes"], {"locale": "de-DE", "promotionalText": "Zu Hause"})
        self.assertEqual(german[2]["data"]["relationships"]["appCustomProductPageVersion"]["data"]["id"], "v1")
        self.assertEqual(keywords[:2], ("POST", LOC + "/loc-en-US/relationships/searchKeywords"))
        self.assertEqual(keywords[2], {"data": [{"type": "appKeywords", "id": "home"}]})
        self.assertIn("  not keywords of the live version yet: 2 terms in 2 locales (en-US, de-DE)", self.lines)


class ExistingPageTest(Case):
    def api(self, state, locs, pool=()):
        return FakeApi({
            "/v1/apps/1/appCustomProductPages": [{"id": "p1", "attributes": {"name": "Gym log"}},
                                                 {"id": "p2", "attributes": {"name": "Plan"}}],
            "/v1/appCustomProductPages/p1/appCustomProductPageVersions": [
                version("REPLACED_WITH_NEW_VERSION", "0"), version(state)],
            "/v1/appCustomProductPages/p2/appCustomProductPageVersions": [version("APPROVED", "2")],
            "/v1/appCustomProductPageVersions/v1/appCustomProductPageLocalizations": locs,
            "/v1/appCustomProductPageVersions/v2/appCustomProductPageLocalizations": [
                loc("en-US", "Plan", ["plan", "log"])],
            POOL + "en-US": [{"id": k} for k in pool],
        })

    def test_changes_only_the_texts_that_differ(self):
        api = self.api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old"), loc("de-DE", "Gleich")])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "New", "de-DE": "Gleich"}}])
        self.assertEqual(api.writes, [("PATCH", LOC + "/loc-en-US", {"data": {
            "type": "appCustomProductPageLocalizations", "id": "loc-en-US",
            "attributes": {"promotionalText": "New"}}})])

    def test_dry_run_writes_nothing(self):
        api = self.api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old", ["weight"])], pool=["log"])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "New", "de-DE": "Neu"},
                             "keywords": {"en-US": ["log"]}}], "--dry-run")
        self.assertEqual(api.writes, [])
        self.assertEqual(self.lines, ["page 'Gym log' version 1 PREPARE_FOR_SUBMISSION (dry run)",
                                      "  promotional text: en-US, de-DE",
                                      "  en-US keywords: - weight",
                                      "  Gym log en-US keywords: + log"])

    def test_an_approved_version_takes_keywords_but_no_text(self):
        api = self.api("APPROVED", [loc("en-US", "Old", ["log", "weight"])], pool=["log", "tracker"])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "New"},
                             "keywords": {"en-US": ["log", "tracker"], "fr-FR": ["suivi"]}}])
        path = LOC + "/loc-en-US/relationships/searchKeywords"
        self.assertEqual([(m, p, terms(b)) for m, p, b in api.writes],
                         [("DELETE", path, ["weight"]), ("POST", path, ["tracker"])])
        self.assertIn("  an approved version takes no promotional text; it differs in: en-US", self.lines)
        self.assertIn("  keywords for locales the page does not have: fr-FR", self.lines)

    def test_every_page_gives_up_its_keywords_before_any_is_added(self):
        api = self.api("APPROVED", [loc("en-US", "Log")], pool=["log", "plan"])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "Log"}, "keywords": {"en-US": ["log"]}},
                            {"name": "Plan", "promotionalText": {"en-US": "Plan"}, "keywords": {"en-US": ["plan"]}}])
        self.assertEqual([(m, terms(b)) for m, _, b in api.writes], [("DELETE", ["log"]), ("POST", ["log"])])

    def test_a_locale_the_json_leaves_out_loses_its_keywords(self):
        api = self.api("APPROVED", [loc("en-US", "Log", ["log"])])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "Log"}, "keywords": {}}])
        self.assertEqual([(m, terms(b)) for m, _, b in api.writes], [("DELETE", ["log"])])

    def test_keywords_that_are_no_table_are_left_alone(self):
        api = self.api("APPROVED", [loc("en-US", "Log", ["log"])])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "Log"}, "keywords": "log, lifting"}])
        self.assertEqual(api.writes, [])

    def test_a_page_in_review_is_left_alone(self):
        api = self.api("WAITING_FOR_REVIEW", [loc("en-US", "Old", ["weight"])], pool=["log"])
        self.run_tool(api, [{"name": "Gym log", "promotionalText": {"en-US": "New"}, "keywords": {"en-US": ["log"]}}])
        self.assertEqual(api.writes, [])
        self.assertEqual(self.lines, ["page 'Gym log': a version is WAITING_FOR_REVIEW, nothing can change now"])


if __name__ == "__main__":
    unittest.main()
