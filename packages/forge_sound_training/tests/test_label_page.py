import json
import tempfile
import threading
import unittest
import urllib.request
from http.server import HTTPServer
from unittest import mock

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

    def test_serves_the_page_over_http(self):
        labelling = label_page.Labelling(self.store, self.config)
        servers = []

        class Server(HTTPServer):
            def __init__(self, address, handler):
                super().__init__(("127.0.0.1", 0), handler)
                servers.append(self)

        with mock.patch.object(label_page, "HTTPServer", Server), mock.patch("builtins.print"):
            thread = threading.Thread(target=label_page.serve, args=(labelling, 0), daemon=True)
            thread.start()
            while not servers:
                pass
        base = f"http://127.0.0.1:{servers[0].server_address[1]}"
        try:
            self.assertIn(b"Gold set", urllib.request.urlopen(base + "/").read())
            clips = json.loads(urllib.request.urlopen(base + "/api/clips").read())
            self.assertEqual(len(clips["clips"]), 3)
            request = urllib.request.Request(
                base + "/api/label/0", data=json.dumps({"label": "snoring"}).encode(), method="POST"
            )
            self.assertEqual(json.loads(urllib.request.urlopen(request).read()), {"saved": True})
            with self.assertRaises(urllib.error.HTTPError):
                urllib.request.urlopen(base + "/api/audio/2")
        finally:
            servers[0].shutdown()
