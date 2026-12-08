import io
import json
import tempfile
import unittest
import urllib.error
from unittest import mock

from forge_sound_training.config import TrainingError
from forge_sound_training.store import BucketStore, LocalStore, open_store


class _Response(io.BytesIO):
    def __enter__(self):
        return self

    def __exit__(self, *args):
        pass


class StoreTest(unittest.TestCase):
    def test_local_store_lists_reads_and_writes(self):
        with tempfile.TemporaryDirectory() as root:
            store = LocalStore(root)
            store.write("a/b/c.json", b"{}", "application/json")
            self.assertEqual(store.list("a/"), ["a/b/c.json"])
            self.assertEqual(store.list("x/"), [])
            self.assertEqual(store.read("a/b/c.json"), b"{}")
            self.assertIsNone(store.read("a/none"))

    def test_bucket_store_pages_and_names_no_object_in_errors(self):
        pages = [
            json.dumps({"items": [{"name": "t/u/1"}], "nextPageToken": "p"}).encode(),
            json.dumps({"items": [{"name": "t/u/0"}]}).encode(),
        ]
        calls = []

        def answer(request, timeout):
            calls.append(request.full_url)
            self.assertEqual(request.get_header("Authorization"), "Bearer token")
            if "alt=media" in request.full_url:
                raise urllib.error.HTTPError(
                    request.full_url, 404 if "none" in request.full_url else 403, "", {}, None
                )
            return _Response(pages.pop(0))

        store = BucketStore("bucket", "token")
        with mock.patch("urllib.request.urlopen", answer):
            self.assertEqual(store.list("t/"), ["t/u/0", "t/u/1"])
            self.assertIn("pageToken=p", calls[1])
            self.assertIsNone(store.read("t/u/none"))
            with self.assertRaises(TrainingError) as raised:
                store.read("t/secret-uid/x")
        self.assertNotIn("secret-uid", str(raised.exception))
        self.assertIn("/o/t%2Fsecret-uid%2Fx?alt=media", calls[-1])

    def test_opens_a_bucket_only_with_a_token(self):
        self.assertIsInstance(open_store("gs://b", "t"), BucketStore)
        self.assertIsInstance(open_store("/tmp/x"), LocalStore)
        with self.assertRaises(TrainingError):
            open_store("gs://b", None)


class CopyTest(unittest.TestCase):
    def test_copies_what_a_run_reads(self):
        from forge_sound_training.store import copy

        from .fixtures import config

        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            source = LocalStore(a)
            for name in [
                "training/u/d/night.json.gz",
                "gold/labels.json",
                "live/m.mlmodel",
                "other/x",
            ]:
                source.write(name, name.encode(), "application/octet-stream")
            source.write("live/release.json", json.dumps({"object": "live/m.mlmodel"}).encode(), "")
            copy(source, LocalStore(b), config())
            self.assertEqual(
                LocalStore(b).list(""),
                [
                    "gold/labels.json",
                    "live/m.mlmodel",
                    "live/release.json",
                    "training/u/d/night.json.gz",
                ],
            )
