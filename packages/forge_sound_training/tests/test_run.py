import json
import os
import tempfile
import unittest
from datetime import UTC, datetime
from unittest import mock

from forge_sound_training import run
from forge_sound_training.gold import GoldSet
from forge_sound_training.store import LocalStore

from .fixtures import config, make_night, random_weights


class _Analysis:
    def confidences(self, model, paths):
        if model is None:
            return [{"cough": 0.3}] * len(paths)
        return [{"cough": 0.9}] * len(paths)


def _write(text):
    def export(*args):
        with open(args[-1], "w") as f:
            f.write(text)

    return export


class RunTest(unittest.TestCase):
    def test_writes_models_and_a_report_of_counts(self):
        with tempfile.TemporaryDirectory() as root:
            weights = os.path.join(root, "yamnet.h5")
            random_weights(weights)
            store_root = os.path.join(root, "store")
            make_night(
                store_root,
                "training/uid-1/2026-12-06",
                [("cough", 0.95, "cough"), ("noise", None, None)],
            )
            make_night(store_root, "training/uid-1/2026-12-07", [("cough", 0.9, None)])
            os.makedirs(os.path.join(store_root, "training/uid-1/2026-12-08"))
            with open(
                os.path.join(store_root, "training/uid-1/2026-12-08/night.json.gz"), "wb"
            ) as f:
                f.write(b"not gzip")
            store = LocalStore(store_root)
            cfg = config()
            GoldSet(
                ["training/uid-1/2026-12-07"],
                {"training/uid-1/2026-12-07/night-s0001.wav": "cough"},
            ).save(store, cfg)
            out = os.path.join(root, "out")
            with (
                mock.patch.object(run.export, "core_ml", _write("core ml")),
                mock.patch.object(run.export, "tflite", _write("tflite")),
            ):
                report = run.run(
                    cfg, store, out, weights, _Analysis(), datetime(2026, 12, 8, 3, 0, tzinfo=UTC)
                )
            self.assertEqual(
                sorted(os.listdir(out)),
                [
                    "report.json",
                    "report.txt",
                    "test-sound-202612080300.mlmodel",
                    "test-sound-202612080300.tflite",
                ],
            )
            with open(os.path.join(out, "report.json")) as f:
                text = f.read()
        self.assertEqual(json.loads(text), report)
        self.assertNotIn("uid-1", text)
        self.assertNotIn("2026-12-0", text)
        self.assertEqual(report["live"]["id"], "builtin-v1")
        self.assertEqual(report["gold"], {"nights": 1, "clips": 1, "dropped": 0})
        self.assertEqual(
            report["skipped"], {"nights": 1, "labels": 0, "clips": 0, "unclassified": 0}
        )
        self.assertTrue(report["beats"])
        self.assertEqual(report["nights"], 1)
        self.assertEqual(report["trained"]["cough"], {"user": 1, "model": 0})
        self.assertEqual(report["trained"]["noise"], {"user": 0, "model": 1})

    def test_without_a_gold_set_makes_no_model_and_says_why(self):
        with tempfile.TemporaryDirectory() as root:
            store_root = os.path.join(root, "store")
            make_night(
                store_root,
                "training/uid-1/2026-12-06",
                [("cough", 0.95, "cough"), ("noise", None, None), ("noise", None, None)],
                unclassified={2},
            )
            out = os.path.join(root, "out")
            # No weights: nothing is trained or embedded.
            report = run.run(config(), LocalStore(store_root), out, None, _Analysis())
            self.assertEqual(sorted(os.listdir(out)), ["report.json", "report.txt"])
            with open(os.path.join(out, "report.txt")) as f:
                text = f.read()
        self.assertIsNone(report["candidate"])
        self.assertEqual(report["reason"], "No gold set to compare on")
        self.assertEqual(report["nights"], 1)
        self.assertEqual(report["examples"]["cough"], {"user": 1, "model": 0})
        self.assertEqual(report["examples"]["noise"], {"user": 0, "model": 1})
        self.assertEqual(report["skipped"]["unclassified"], 1)
        self.assertFalse(report["beats"])
        self.assertIn("No candidate: No gold set to compare on", text)

    def test_nothing_to_train_on_makes_no_model_and_says_why(self):
        with tempfile.TemporaryDirectory() as root:
            weights = os.path.join(root, "yamnet.h5")
            random_weights(weights)
            store_root = os.path.join(root, "store")
            make_night(store_root, "training/uid-1/2026-12-06", [("speech", 0.7, None)])
            make_night(store_root, "training/uid-1/2026-12-07", [("cough", 0.9, "cough")])
            store = LocalStore(store_root)
            cfg = config()
            GoldSet(
                ["training/uid-1/2026-12-07"],
                {"training/uid-1/2026-12-07/night-s0001.wav": "cough"},
            ).save(store, cfg)
            out = os.path.join(root, "out")
            report = run.run(cfg, store, out, weights, _Analysis())
            self.assertEqual(sorted(os.listdir(out)), ["report.json", "report.txt"])
        self.assertIsNone(report["candidate"])
        self.assertEqual(report["reason"], "Nothing to train on")
        self.assertEqual(report["nights"], 1)
        self.assertEqual(sum(c["user"] + c["model"] for c in report["examples"].values()), 0)
        self.assertFalse(report["beats"])
