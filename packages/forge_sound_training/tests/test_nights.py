import gzip
import json
import os
import tempfile
import unittest

from forge_sound_training.nights import clips, night_folders, read_night
from forge_sound_training.store import LocalStore

from .fixtures import config, make_night


class NightsTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.root = self.folder.name
        self.store = LocalStore(self.root)
        self.config = config()

    def tearDown(self):
        self.folder.cleanup()

    def test_reads_the_model_and_the_user_per_clip(self):
        make_night(
            self.root,
            "training/u1/2026-12-06",
            [("snoring", 0.8, None), ("noise", None, "cough"), ("speech", 0.7, "speech")],
        )
        night = read_night(self.store, self.config, "training/u1/2026-12-06")
        self.assertEqual(
            [(c.file, c.kind, c.confidence, c.label) for c in night.clips],
            [
                ("night-s0001.wav", "snoring", 0.8, None),
                ("night-s0002.wav", "noise", None, "cough"),
                ("night-s0003.wav", "speech", 0.7, "speech"),
            ],
        )
        self.assertEqual(night.clips[0].key, "training/u1/2026-12-06/night-s0001.wav")
        self.assertTrue(night.audio(night.clips[1]).startswith(b"RIFF"))

    def test_lists_nights_by_their_manifest(self):
        make_night(self.root, "training/u1/2026-12-06", [])
        make_night(self.root, "training/u2/2026-12-07", [], segments=False)
        os.makedirs(os.path.join(self.root, "training/u3/2026-12-08"))
        self.assertEqual(
            night_folders(self.store, self.config),
            ["training/u1/2026-12-06", "training/u2/2026-12-07"],
        )

    def test_a_night_without_segments_has_no_audio(self):
        make_night(self.root, "training/u1/2026-12-06", [("cough", 0.9, None)], segments=False)
        night = read_night(self.store, self.config, "training/u1/2026-12-06")
        self.assertIsNone(night.audio(night.clips[0]))

    def test_a_cut_last_line_and_a_missing_log_are_survived(self):
        log = (
            '{"type":"start","startedAt":"2026-12-06T23:00:00.000+01:00"}\n'
            '{"type":"sound","at":5.0,"seconds":1.2,"peak":-30,"file":"a-s0001.m4a"}\n'
            '{"type":"event","at":5.0,"kind":"cough","label":"co'
        )
        found = clips(
            "n", {"log": log, "sounds": [{"at": "2026-12-06T22:00:05.010Z", "label": "speech"}]}
        )
        self.assertEqual(
            [(c.file, c.kind, c.label) for c in found], [("a-s0001.m4a", None, "speech")]
        )
        self.assertEqual(clips("n", {"log": None, "sounds": []}), [])

    def test_a_label_far_from_any_sound_is_not_used(self):
        log = (
            '{"type":"start","startedAt":"2026-12-06T23:00:00.000Z"}\n'
            '{"type":"sound","at":5.0,"seconds":1.2,"peak":-30,"file":"a-s0001.m4a"}\n'
        )
        found = clips(
            "n", {"log": log, "sounds": [{"at": "2026-12-06T23:00:07Z", "label": "cough"}]}
        )
        self.assertIsNone(found[0].label)

    def test_reads_a_gzipped_manifest(self):
        path = os.path.join(self.root, "training/u1/d/night.json.gz")
        os.makedirs(os.path.dirname(path))
        with open(path, "wb") as f:
            f.write(gzip.compress(json.dumps({"log": "", "sounds": []}).encode()))
        self.assertEqual(read_night(self.store, self.config, "training/u1/d").clips, [])
