import gzip
import json
import os
import tempfile
import unittest

from forge_sound_training.nights import night_folders, parse_night, read_night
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
        self.assertEqual([c.unclassified for c in night.clips], [False, False, False])
        self.assertEqual(night.clips[0].key, "training/u1/2026-12-06/night-s0001.wav")
        self.assertTrue(night.audio(night.clips[1]).startswith(b"RIFF"))

    def test_reads_a_failed_classification(self):
        make_night(
            self.root,
            "training/u1/2026-12-06",
            [("noise", None, None), ("noise", None, None)],
            unclassified={1},
        )
        night = read_night(self.store, self.config, "training/u1/2026-12-06")
        self.assertEqual([c.unclassified for c in night.clips], [False, True])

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
        found = parse_night(
            "n",
            {"log": log, "sounds": [{"at": "2026-12-06T22:00:05.010Z", "label": "speech"}]},
            None,
        ).clips
        self.assertEqual(
            [(c.file, c.kind, c.label) for c in found], [("a-s0001.m4a", None, "speech")]
        )
        self.assertEqual(parse_night("n", {"log": None, "sounds": []}, None).clips, [])

    def test_a_label_far_from_any_sound_is_not_used(self):
        log = (
            '{"type":"start","startedAt":"2026-12-06T23:00:00.000Z"}\n'
            '{"type":"sound","at":5.0,"seconds":1.2,"peak":-30,"file":"a-s0001.m4a"}\n'
        )
        found = parse_night(
            "n", {"log": log, "sounds": [{"at": "2026-12-06T23:00:07Z", "label": "cough"}]}, None
        ).clips
        self.assertIsNone(found[0].label)

    def test_reads_a_gzipped_manifest(self):
        path = os.path.join(self.root, "training/u1/d/night.json.gz")
        os.makedirs(os.path.dirname(path))
        with open(path, "wb") as f:
            f.write(gzip.compress(json.dumps({"log": "", "sounds": []}).encode()))
        self.assertEqual(read_night(self.store, self.config, "training/u1/d").clips, [])

    def _write(self, folder, data):
        path = os.path.join(self.root, folder, "night.json.gz")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)

    def test_an_unreadable_manifest_is_no_night(self):
        self._write("training/u1/a", b"not gzip")
        self._write("training/u1/b", gzip.compress(b"{not json"))
        self._write("training/u1/c", gzip.compress(b'["a list"]'))
        self._write("training/u1/d", gzip.compress(b'{"log": 3, "sounds": []}'))
        self._write("training/u1/e", gzip.compress(b'{"log": "", "sounds": {}}'))
        for day in "abcde":
            self.assertIsNone(read_night(self.store, self.config, "training/u1/" + day), day)

    def test_a_start_without_a_time_zone_is_no_night(self):
        log = '{"type":"start","startedAt":"2026-12-06T23:00:00"}\n'
        self.assertIsNone(parse_night("n", {"log": log, "sounds": []}, None))

    def test_unreadable_labels_and_sound_lines_are_left_out_and_counted(self):
        log = (
            '{"type":"start","startedAt":"2026-12-06T23:00:00.000Z"}\n'
            '{"type":"sound","at":5.0,"seconds":1.2,"peak":-30,"file":"a-s0001.m4a"}\n'
            '{"type":"event","at":5.0,"kind":"cough","confidence":"high"}\n'
            '{"type":"sound","at":9.0,"seconds":1.2,"peak":-30}\n'
            '{"type":"sound","at":"late","file":"a-s0003.m4a"}\n'
            '{"type":"event","at":null,"kind":"cough"}\n'
        )
        sounds = [
            {"at": "2026-12-06T23:00:05", "label": "speech"},
            {"at": "2026-12-06T23:00:05Z"},
            {"at": 5, "label": "speech"},
            {"at": "2026-12-06T23:00:05Z", "label": 3},
            "not a sound",
            {"at": "2026-12-06T23:00:05.010Z", "label": "cough"},
        ]
        night = parse_night("n", {"log": log, "sounds": sounds}, None)
        self.assertEqual(
            [(c.file, c.kind, c.confidence, c.label) for c in night.clips],
            [("a-s0001.m4a", "cough", None, "cough")],
        )
        self.assertEqual((night.bad_labels, night.bad_clips), (5, 2))
