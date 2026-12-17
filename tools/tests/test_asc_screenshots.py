import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
import asc_screenshots as tool  # noqa: E402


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
        if path == "/v1/appScreenshotSets":
            return {"data": {"id": "newset"}}
        return None


PAGES = {
    "/v1/apps/1/appCustomProductPages": [
        {"id": "p1", "attributes": {"name": "Gym log"}},
        {"id": "p2", "attributes": {"name": "Smart alarm"}},
    ],
    "/v1/appCustomProductPages/p2/appCustomProductPageVersions": [
        {"id": "v-old", "attributes": {"version": "1", "state": "APPROVED"}},
        {"id": "v2", "attributes": {"version": "2", "state": "PREPARE_FOR_SUBMISSION"}},
    ],
    "/v1/appCustomProductPageVersions/v2/appCustomProductPageLocalizations": [
        {"id": "loc-de", "attributes": {"locale": "de-DE"}},
    ],
}


class ParseTest(unittest.TestCase):
    def test_todays_usage(self):
        self.assertEqual(tool.parse(["1", "APP_IPHONE_67", "en-US", "a.png"]),
                         (False, None, "1", "APP_IPHONE_67", "en-US", ["a.png"]))

    def test_flags(self):
        self.assertEqual(tool.parse(["--dry-run", "--page", "Gym log", "1", "D", "de-DE", "a", "b"]),
                         (True, "Gym log", "1", "D", "de-DE", ["a", "b"]))

    def test_too_few(self):
        with self.assertRaises(SystemExit):
            tool.parse(["--page", "Gym log", "1", "D", "de-DE"])


class PageTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.files = []
        for name in ("1.png", "2.png"):
            path = os.path.join(self.dir.name, name)
            with open(path, "wb") as f:
                f.write(b"png")
            self.files.append(path)

    def tearDown(self):
        self.dir.cleanup()

    def argv(self, *flags):
        return [*flags, "--page", "Smart alarm", "1", "APP_IPHONE_67", "de-DE", *self.files]

    def test_picks_the_editable_version_and_locale(self):
        api = FakeApi(PAGES)
        self.assertEqual(tool.page_localization(api, "1", "Smart alarm", "de-DE"),
                         ("appCustomProductPageLocalizations", "loc-de",
                          "page 'Smart alarm' version 2 PREPARE_FOR_SUBMISSION"))

    def test_unknown_page_or_locale_stops(self):
        api = FakeApi(PAGES)
        with self.assertRaises(SystemExit):
            tool.page_localization(api, "1", "Snoring", "de-DE")
        with self.assertRaises(SystemExit):
            tool.page_localization(api, "1", "Smart alarm", "fr-FR")

    def test_dry_run_changes_nothing(self):
        gets = dict(PAGES)
        gets["/v1/appCustomProductPageLocalizations/loc-de/appScreenshotSets"] = [{"id": "s1"}]
        gets["/v1/appScreenshotSets/s1/appScreenshots"] = [{"id": "old1"}, {"id": "old2"}, {"id": "old3"}]
        api, lines = FakeApi(gets), []
        tool.run(api, self.argv("--dry-run"), out=lines.append)
        self.assertEqual(api.writes, [])
        self.assertIn("would replace the 3 screenshots of the APP_IPHONE_67 de-DE set with 2", lines[1])

    def test_creates_the_set_on_the_page_localization_in_order(self):
        gets = dict(PAGES)
        gets["/v1/appCustomProductPageLocalizations/loc-de/appScreenshotSets"] = []
        api = FakeApi(gets)
        uploaded = []
        original = tool.upload
        tool.upload = lambda call, set_id, path: uploaded.append(path) or "shot" + str(len(uploaded))
        try:
            tool.run(api, self.argv(), out=lambda line: None)
        finally:
            tool.upload = original
        create = api.writes[0]
        self.assertEqual(create[2]["data"]["relationships"],
                         {"appCustomProductPageLocalization": {
                             "data": {"type": "appCustomProductPageLocalizations", "id": "loc-de"}}})
        self.assertEqual(uploaded, self.files)
        self.assertEqual(api.writes[-1][1], "/v1/appScreenshotSets/newset/relationships/appScreenshots")
        self.assertEqual([d["id"] for d in api.writes[-1][2]["data"]], ["shot1", "shot2"])

    def test_missing_file_stops_before_any_call(self):
        api = FakeApi({})
        with self.assertRaises(SystemExit):
            tool.run(api, ["--page", "Smart alarm", "1", "D", "de-DE", "/nope.png"])
        self.assertEqual(api.writes, [])


if __name__ == "__main__":
    unittest.main()
