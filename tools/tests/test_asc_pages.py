import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import asc_pages as tool  # noqa: E402

LOC = "/v1/appCustomProductPageLocalizations"
POOL = "/v1/apps/1/searchKeywords?filter[platform]=IOS&filter[locale]="
IN_REVIEW = ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "ACCEPTED")


class FakeApi:
    """Answers GETs from a path table and records every other call; refuses
    the write `refuse` picks, the way asc_screenshots.call stops on an error."""

    def __init__(self, gets, refuse=lambda method, path, body: False):
        self.gets = gets
        self.refuse = refuse
        self.writes = []

    def __call__(self, method, path, body=None):
        if method == "GET":
            for prefix, answer in self.gets.items():
                if path.startswith(prefix):
                    return {"data": answer}
            raise AssertionError("unexpected GET " + path)
        if self.refuse(method, path, body):
            sys.exit(f"{method} {path}: 409")
        self.writes.append((method, path, body))
        if path == "/v1/appCustomProductPages":
            return {"data": {"id": "new"}}
        if path == LOC:
            return {"data": {"id": "loc-" + body["data"]["attributes"]["locale"]}}
        return None


def loc(locale, text, assigned=(), page="a"):
    return {"id": f"{page}-{locale}", "attributes": {"locale": locale, "promotionalText": text},
            "relationships": {"searchKeywords": {"data": [{"type": "appKeywords", "id": k} for k in assigned]}}}


def version(state, number="1"):
    return {"id": "v" + number, "attributes": {"version": number, "state": state}}


def page(name, texts=None, **more):
    return {"name": name, "promotionalText": texts or {"en-US": "Text"}, **more}


def api(state_a, locs_a, locs_b=(), pool=(), **more):
    """Two pages: Page A with a replaced version and one in state_a, Page B approved."""
    return FakeApi({
        "/v1/apps/1/appCustomProductPages": [{"id": "pa", "attributes": {"name": "Page A"}},
                                             {"id": "pb", "attributes": {"name": "Page B"}}],
        "/v1/appCustomProductPages/pa/appCustomProductPageVersions": [
            version("REPLACED_WITH_NEW_VERSION", "0"), version(state_a)],
        "/v1/appCustomProductPages/pb/appCustomProductPageVersions": [version("APPROVED", "2")],
        "/v1/appCustomProductPageVersions/v1/appCustomProductPageLocalizations": list(locs_a),
        "/v1/appCustomProductPageVersions/v2/appCustomProductPageLocalizations": list(locs_b),
        POOL + "en-US": [{"id": k} for k in pool],
        POOL + "de-DE": [],
    }, **more)


def terms(body):
    return [k["id"] for k in body["data"]]


class Case(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.lines = []

    def tearDown(self):
        self.dir.cleanup()

    def run_tool(self, fake, pages, *args):
        path = os.path.join(self.dir.name, "pages.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"pages": pages}, f)
        flags = [a for a in args if a == "--dry-run"]
        tool.run(fake, flags + ["1", path] + [a for a in args if a != "--dry-run"], out=self.lines.append)

    def stops(self, fake, pages, *args):
        with self.assertRaises(SystemExit) as stop:
            self.run_tool(fake, pages, *args)
        return str(stop.exception)

    def keyword_writes(self, fake):
        return [(m, p.split("/")[3], terms(b)) for m, p, b in fake.writes]


class ParseTest(unittest.TestCase):
    def test_usage(self):
        self.assertEqual(tool.parse(["1", "p.json"]), (False, "1", "p.json", []))
        self.assertEqual(tool.parse(["--dry-run", "1", "p.json", "Page A", "Page B"]),
                         (True, "1", "p.json", ["Page A", "Page B"]))

    def test_too_few_or_unknown_flag(self):
        for argv in (["1"], ["--dry-run", "1"], ["--page", "1", "p.json"]):
            with self.assertRaises(SystemExit):
                tool.parse(argv)


class LoadTest(Case):
    """A bad JSON stops the run before any call."""

    def test_stops_on_a_name_the_json_lacks(self):
        self.assertIn("Page C", self.stops(FakeApi({}), [page("Page A")], "Page C"))

    def test_stops_on_a_long_text(self):
        self.assertIn("171", self.stops(FakeApi({}), [page("Page A", {"en-US": "x" * 171})]))

    def test_stops_on_a_page_without_text(self):
        for pages in ([{"name": "Page A", "promotionalText": {}}], [page("Page B"), {"name": "Page A"}]):
            self.assertIn("Page A: no promotionalText", self.stops(FakeApi({}), pages))

    def test_stops_on_a_term_on_two_pages(self):
        pages = [page(n, keywords={"en-US": ["alpha"]}) for n in ("Page A", "Page B")]
        self.assertIn("'alpha' is on two pages", self.stops(FakeApi({}), pages))

    def test_the_same_term_in_two_locales_is_fine(self):
        fake = api("APPROVED", [loc("en-US", "Text")], [loc("en-US", "Text", page="b")])
        self.run_tool(fake, [page("Page A", keywords={"en-US": ["alpha"]}),
                             page("Page B", keywords={"de-DE": ["alpha"]})])
        self.assertEqual(fake.writes, [])


class IdTest(Case):
    def test_an_id_app_store_connect_lacks_stops(self):
        fake = api("APPROVED", [loc("en-US", "Text")])
        self.assertIn("no page with its id gone", self.stops(fake, [page("Page A", id="gone")]))
        self.assertEqual(fake.writes, [])

    def test_a_page_renamed_in_app_store_connect_stops_instead_of_a_second_page(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Text")])
        self.assertIn("is named 'Page A'", self.stops(fake, [page("Page C", id="pa")]))
        self.assertEqual(fake.writes, [])

    def test_a_page_is_found_by_its_id(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old")])
        self.run_tool(fake, [page("Page A", {"en-US": "New"}, id="pa")])
        self.assertEqual([(m, p) for m, p, _ in fake.writes], [("PATCH", LOC + "/a-en-US")])


class NewPageTest(Case):
    PAGE = page("Page C", {"en-US": "English", "de-DE": "Deutsch"},
                keywords={"en-US": ["alpha", "beta"], "de-DE": ["gamma"]})

    def api(self):
        fake = api("APPROVED", [loc("en-US", "Text")], pool=["alpha", "delta"])
        fake.gets = {
            "/v1/appCustomProductPages/new/appCustomProductPageVersions": [version("PREPARE_FOR_SUBMISSION", "9")],
            "/v1/appCustomProductPageVersions/v9/appCustomProductPageLocalizations": [
                loc("en-US", "English", page="new")],
            **fake.gets,
        }
        return fake

    def test_dry_run_writes_nothing(self):
        fake = self.api()
        self.run_tool(fake, [self.PAGE], "--dry-run")
        self.assertEqual(fake.writes, [])
        self.assertEqual(self.lines, ["page 'Page C': to create, with 2 localizations",
                                      "  en-US keywords: + alpha",
                                      "  en-US not keywords of the live version yet: beta",
                                      "  de-DE not keywords of the live version yet: gamma",
                                      "dry run: nothing changed"])

    def test_creates_the_page_its_localizations_and_the_keywords_apple_takes(self):
        fake = self.api()
        self.run_tool(fake, [self.PAGE])
        create, german, keywords = fake.writes
        self.assertEqual(create[:2], ("POST", "/v1/appCustomProductPages"))
        self.assertEqual(create[2]["data"]["attributes"], {"name": "Page C"})
        self.assertEqual(create[2]["data"]["relationships"]["app"]["data"], {"type": "apps", "id": "1"})
        made_version, made_loc = create[2]["included"]
        self.assertEqual(create[2]["data"]["relationships"]["appCustomProductPageVersions"]["data"][0]["id"],
                         made_version["id"])
        self.assertEqual(made_version["relationships"]["appCustomProductPageLocalizations"]["data"][0]["id"],
                         made_loc["id"])
        self.assertEqual(made_loc["attributes"], {"locale": "en-US", "promotionalText": "English"})
        self.assertEqual(german[:2], ("POST", LOC))
        self.assertEqual(german[2]["data"]["attributes"], {"locale": "de-DE", "promotionalText": "Deutsch"})
        self.assertEqual(german[2]["data"]["relationships"]["appCustomProductPageVersion"]["data"]["id"], "v9")
        self.assertEqual(keywords, ("POST", LOC + "/new-en-US/relationships/searchKeywords",
                                    {"data": [{"type": "appKeywords", "id": "alpha"}]}))


class ExistingPageTest(Case):
    def test_changes_only_the_texts_that_differ(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old"), loc("de-DE", "Gleich")])
        self.run_tool(fake, [page("Page A", {"en-US": "New", "de-DE": "Gleich"})])
        self.assertEqual(fake.writes, [("PATCH", LOC + "/a-en-US", {"data": {
            "type": "appCustomProductPageLocalizations", "id": "a-en-US",
            "attributes": {"promotionalText": "New"}}})])

    def test_dry_run_writes_nothing(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old", ["gamma"])], pool=["alpha"])
        self.run_tool(fake, [page("Page A", {"en-US": "New", "de-DE": "Neu"},
                                  keywords={"en-US": ["alpha"], "de-DE": ["beta"]})], "--dry-run")
        self.assertEqual(fake.writes, [])
        self.assertEqual(self.lines, ["page 'Page A' version 1 PREPARE_FOR_SUBMISSION",
                                      "  promotional text: en-US, de-DE",
                                      "  en-US keywords: - gamma",
                                      "  en-US keywords: + alpha",
                                      "  de-DE not keywords of the live version yet: beta",
                                      "dry run: nothing changed"])

    def test_an_approved_version_takes_keywords_but_no_text(self):
        fake = api("APPROVED", [loc("en-US", "Old", ["alpha", "gamma"])], pool=["alpha", "beta"])
        self.run_tool(fake, [page("Page A", {"en-US": "New"},
                                  keywords={"en-US": ["alpha", "beta"], "fr-FR": ["delta"]})])
        self.assertEqual(self.keyword_writes(fake), [("DELETE", "a-en-US", ["gamma"]), ("POST", "a-en-US", ["beta"])])
        self.assertIn("  an approved version takes no promotional text; it differs in: en-US", self.lines)
        self.assertIn("  keywords for locales the page does not have: fr-FR", self.lines)

    def test_every_page_gives_up_its_keywords_before_any_is_added(self):
        fake = api("APPROVED", [loc("en-US", "Text")], [loc("en-US", "Text", ["alpha", "beta"], page="b")],
                   pool=["alpha", "beta"])
        self.run_tool(fake, [page("Page A", keywords={"en-US": ["alpha"]}),
                             page("Page B", keywords={"en-US": ["beta"]})])
        self.assertEqual(self.keyword_writes(fake), [("DELETE", "b-en-US", ["alpha"]), ("POST", "a-en-US", ["alpha"])])

    def test_a_locale_the_table_leaves_out_loses_its_keywords(self):
        fake = api("APPROVED", [loc("en-US", "Text", ["alpha"])])
        self.run_tool(fake, [page("Page A", keywords={})])
        self.assertEqual(self.keyword_writes(fake), [("DELETE", "a-en-US", ["alpha"])])

    def test_a_page_without_a_keyword_table_keeps_its_keywords(self):
        for more in ({}, {"keywords": "alpha, beta"}):
            fake = api("APPROVED", [loc("en-US", "Text", ["alpha"])])
            self.run_tool(fake, [page("Page A", **more)])
            self.assertEqual(fake.writes, [])

    def test_a_page_in_review_is_left_alone(self):
        for state in IN_REVIEW:
            fake = api(state, [loc("en-US", "Old", ["gamma"])], pool=["alpha"])
            self.lines = []
            self.run_tool(fake, [page("Page A", {"en-US": "New"}, keywords={"en-US": ["alpha"]})])
            self.assertEqual(fake.writes, [])
            self.assertEqual(self.lines, [f"page 'Page A': a version is {state}, nothing can change now"])

    def test_a_page_not_named_on_the_command_line_is_left_alone(self):
        fake = api("APPROVED", [loc("en-US", "Old", ["gamma"])], [loc("en-US", "Text", page="b")], pool=["alpha"])
        self.run_tool(fake, [page("Page A", {"en-US": "New"}, keywords={"en-US": ["alpha"]}),
                             page("Page B", keywords={"en-US": []})], "Page B")
        self.assertEqual(fake.writes, [])
        self.assertEqual(self.lines, ["page 'Page B' version 2 APPROVED"])


class ConflictTest(Case):
    """A term to add that stays on another page stops the run before any write."""

    PAGES = [page("Page A", {"en-US": "New"}, keywords={"en-US": []}),
             page("Page B", keywords={"en-US": ["alpha"]})]

    def test_the_page_that_holds_the_term_is_not_in_this_run(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old", ["alpha"])],
                   [loc("en-US", "Text", ["beta"], page="b")], pool=["alpha"])
        said = self.stops(fake, self.PAGES, "Page B")
        self.assertIn("Page B en-US: 'alpha' stays assigned on page 'Page A'", said)
        self.assertEqual(fake.writes, [])

    def test_the_page_that_holds_the_term_is_in_review(self):
        fake = api("IN_REVIEW", [loc("en-US", "Old", ["alpha"])], [loc("en-US", "Text", page="b")], pool=["alpha"])
        self.assertIn("stays assigned on page 'Page A'", self.stops(fake, self.PAGES))
        self.assertEqual(fake.writes, [])

    def test_the_page_that_holds_the_term_has_no_keyword_table(self):
        fake = api("APPROVED", [loc("en-US", "Text", ["alpha"])], [loc("en-US", "Text", page="b")], pool=["alpha"])
        self.assertIn("stays assigned", self.stops(fake, [page("Page A"), self.PAGES[1]]))
        self.assertEqual(fake.writes, [])

    def test_a_term_the_run_takes_off_the_other_page_is_no_conflict(self):
        fake = api("PREPARE_FOR_SUBMISSION", [loc("en-US", "Old", ["alpha"])],
                   [loc("en-US", "Text", page="b")], pool=["alpha"])
        self.run_tool(fake, self.PAGES)
        self.assertEqual([(m, p.split("/")[3]) for m, p, _ in fake.writes],
                         [("PATCH", "a-en-US"), ("DELETE", "a-en-US"), ("POST", "b-en-US")])


class RefusedWriteTest(Case):
    PAGES = [page("Page A", {"en-US": "Text", "de-DE": "Text"}, keywords={"en-US": ["alpha"], "de-DE": ["beta"]}),
             page("Page B", keywords={"en-US": ["gamma"]})]

    def api(self, a_en=(), a_de=(), b_en=(), **more):
        fake = api("APPROVED", [loc("en-US", "Text", a_en), loc("de-DE", "Text", a_de)],
                   [loc("en-US", "Text", b_en, page="b")], pool=["alpha", "gamma"], **more)
        fake.gets[POOL + "de-DE"] = [{"id": "beta"}]
        return fake

    def test_a_run_apple_stops_in_the_middle_is_finished_by_the_next(self):
        fake = self.api(a_en=["old"], refuse=lambda method, path, body: method == "POST" and "a-de-DE" in path)
        self.assertIn("409", self.stops(fake, self.PAGES))
        self.assertEqual(self.keyword_writes(fake), [("DELETE", "a-en-US", ["old"]), ("POST", "a-en-US", ["alpha"])])
        again = self.api(a_en=["alpha"])
        self.run_tool(again, self.PAGES)
        self.assertEqual(self.keyword_writes(again), [("POST", "a-de-DE", ["beta"]), ("POST", "b-en-US", ["gamma"])])
        done = self.api(a_en=["alpha"], a_de=["beta"], b_en=["gamma"])
        self.run_tool(done, self.PAGES)
        self.assertEqual(done.writes, [])


if __name__ == "__main__":
    unittest.main()
