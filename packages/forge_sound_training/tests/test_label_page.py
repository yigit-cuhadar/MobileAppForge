import json
import tempfile
import threading
import unittest
import urllib.error
import urllib.request

from forge_sound_training import label_page
from forge_sound_training.gold import GoldSet
from forge_sound_training.store import LocalStore

from .fixtures import config, make_night


class LabellingTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        root = self.folder.name
        make_night(root, "training/u/d1", [("snoring", 0.9, None), ("noise", None, None)])
        make_night(root, "training/u/d2", [("cough", 0.9, None)], segments=False)
        self.store = LocalStore(root)
        self.config = config()
        GoldSet(["training/u/d1", "training/u/d2"], {}).save(self.store, self.config)

    def tearDown(self):
        self.folder.cleanup()

    def test_lists_plays_and_saves_each_answer(self):
        labelling = label_page.Labelling(self.store, self.config)
        listing = labelling.listing()
        self.assertEqual(listing["labels"], ["snoring", "cough", "speech", "noise"])
        self.assertEqual(
            [(c["night"], c["day"], c["audio"]) for c in listing["clips"]],
            [(1, "d1", True), (1, "d1", True), (2, "d2", False)],
        )
        data, kind = labelling.audio(0)
        self.assertTrue(data.startswith(b"RIFF"))
        self.assertEqual(kind, "audio/wav")
        labelling.label(1, "noise")
        self.assertEqual(
            GoldSet.load(self.store, self.config).labels, {"training/u/d1/night-s0002.wav": "noise"}
        )

    def _serve(self):
        httpd, url = label_page.server(label_page.Labelling(self.store, self.config), 0)
        threading.Thread(target=httpd.serve_forever, daemon=True).start()
        self.addCleanup(httpd.server_close)
        self.addCleanup(httpd.shutdown)
        base, token = url.split("/?token=")
        return base, token

    def _call(self, url, body=None, headers=None):
        request = urllib.request.Request(url, data=body, headers=headers or {})
        try:
            with urllib.request.urlopen(request) as response:
                return response.status, response.read()
        except urllib.error.HTTPError as error:
            return error.code, b""

    def test_serves_the_page_over_http(self):
        base, token = self._serve()
        self.assertIn(b"Gold set", self._call(base + "/")[1])
        status, body = self._call(f"{base}/api/clips?token={token}")
        self.assertEqual(len(json.loads(body)["clips"]), 3)
        status, body = self._call(
            f"{base}/api/label/0?token={token}",
            json.dumps({"label": "snoring"}).encode(),
            {"Content-Type": "application/json"},
        )
        self.assertEqual(json.loads(body), {"saved": True})
        self.assertEqual(self._call(f"{base}/api/audio/0?token={token}")[0], 200)
        self.assertEqual(self._call(f"{base}/api/audio/2?token={token}")[0], 404)
        self.assertEqual(self._call(f"{base}/api/audio/9?token={token}")[0], 404)

    def test_refuses_calls_without_the_token(self):
        base, token = self._serve()
        self.assertEqual(self._call(f"{base}/api/clips")[0], 403)
        self.assertEqual(self._call(f"{base}/api/audio/0?token=guess")[0], 403)
        status, _ = self._call(
            f"{base}/api/label/0",
            json.dumps({"label": "snoring"}).encode(),
            {"Content-Type": "application/json"},
        )
        self.assertEqual(status, 403)
        self.assertEqual(GoldSet.load(self.store, self.config).labels, {})

    def test_refuses_another_host(self):
        base, token = self._serve()
        port = base.rsplit(":", 1)[1]
        status, _ = self._call(f"{base}/api/clips?token={token}", headers={"Host": "evil.test"})
        self.assertEqual(status, 403)
        status, _ = self._call(
            f"{base}/api/clips?token={token}", headers={"Host": f"localhost:{port}"}
        )
        self.assertEqual(status, 200)

    def test_a_label_must_be_json(self):
        base, token = self._serve()
        label = json.dumps({"label": "snoring"}).encode()
        for kind in ("text/plain", "application/x-www-form-urlencoded"):
            status, _ = self._call(
                f"{base}/api/label/0?token={token}", label, {"Content-Type": kind}
            )
            self.assertEqual(status, 415)
        status, _ = self._call(
            f"{base}/api/label/0?token={token}",
            json.dumps({"label": "not one"}).encode(),
            {"Content-Type": "application/json; charset=utf-8"},
        )
        self.assertEqual(status, 400)
        self.assertEqual(GoldSet.load(self.store, self.config).labels, {})
