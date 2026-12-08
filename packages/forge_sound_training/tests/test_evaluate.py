import tempfile
import unittest

from forge_sound_training import evaluate
from forge_sound_training.gold import GoldSet
from forge_sound_training.nights import Clip, Night, read_night
from forge_sound_training.store import LocalStore

from .fixtures import config, make_night


class DecideTest(unittest.TestCase):
    def test_decides_as_the_app(self):
        cfg = config()
        self.assertEqual(
            evaluate.decide({"snoring": 0.7, "cough": 0.65, "noise": 0.9}, cfg), "snoring"
        )
        self.assertEqual(evaluate.decide({"snoring": 0.59, "laughter": 0.99}, cfg), "noise")
        self.assertEqual(evaluate.decide({"whispering": 0.8, "speech": 0.1}, cfg), "speech")
        self.assertEqual(evaluate.decide({"speech": 0.7, "cough": 0.7}, cfg), "cough")
        self.assertEqual(evaluate.decide({}, cfg), "noise")


class MetricsTest(unittest.TestCase):
    def test_per_class_scores(self):
        truth = ["snoring", "snoring", "cough", "noise"]
        predicted = ["snoring", "noise", "cough", "cough"]
        m = evaluate.metrics(truth, predicted, ["snoring", "cough", "speech", "noise"])
        self.assertEqual(
            m["classes"]["snoring"], {"precision": 1.0, "recall": 0.5, "f1": 0.6667, "support": 2}
        )
        self.assertEqual(m["classes"]["cough"]["precision"], 0.5)
        self.assertEqual(m["classes"]["speech"]["support"], 0)
        self.assertEqual(m["macroF1"], round((0.6667 + 0.6667 + 0.0) / 3, 4))
        self.assertEqual(m["accuracy"], 0.5)


class _Analysis:
    def __init__(self, answers):
        self.answers = answers
        self.seen = {}

    def confidences(self, model, paths):
        self.seen[model] = len(paths)
        return self.answers[model][: len(paths)]


class CompareTest(unittest.TestCase):
    def test_scores_both_models_on_the_clips_both_classified(self):
        with tempfile.TemporaryDirectory() as root:
            make_night(
                root,
                "training/u/g",
                [
                    ("snoring", 0.9, None),
                    ("cough", 0.9, None),
                    ("speech", 0.9, None),
                    ("cough", 0.9, None),
                ],
            )
            cfg = config()
            store = LocalStore(root)
            night = read_night(store, cfg, "training/u/g")
            gold = GoldSet(
                ["training/u/g"],
                {
                    "training/u/g/night-s0001.wav": "snoring",
                    "training/u/g/night-s0002.wav": "noise",
                    "training/u/g/night-s0004.wav": "cough",
                },
            )
            analysis = _Analysis(
                {
                    None: [{"snoring": 0.9}, {"cough": 0.8}, None],
                    "c.mlmodel": [{"snoring": 0.9}, None, {"cough": 0.9}],
                }
            )
            scores = evaluate.compare(
                [night], gold, cfg, {"live": None, "candidate": "c.mlmodel"}, analysis
            )
        self.assertEqual(analysis.seen, {None: 3, "c.mlmodel": 3})
        # Only the first clip was classified by both.
        self.assertEqual((scores["clips"], scores["dropped"]), (1, 2))
        self.assertEqual(scores["models"]["live"]["accuracy"], 1.0)
        self.assertEqual(scores["models"]["candidate"]["accuracy"], 1.0)
        self.assertEqual(scores["models"]["live"]["classes"]["snoring"]["support"], 1)
        self.assertEqual(scores["models"]["candidate"]["classes"]["cough"]["support"], 0)

    def test_a_clip_whose_audio_cannot_be_read_is_dropped(self):
        night = Night("training/u/g", [Clip("training/u/g", "a.wav", None, None, None)], b"bad")
        gold = GoldSet(["training/u/g"], {"training/u/g/a.wav": "cough"})
        analysis = _Analysis({None: []})
        scores = evaluate.compare([night], gold, config(), {"live": None}, analysis)
        self.assertEqual((scores["clips"], scores["dropped"]), (0, 1))
        self.assertEqual(analysis.seen, {})


class RenderTest(unittest.TestCase):
    def test_shows_counts_and_scores(self):
        m = evaluate.metrics(["cough"], ["cough"], ["cough", "noise"])
        text = evaluate.render(
            {
                "candidate": {"id": "c-1", "metrics": m},
                "live": {"id": "l-1", "metrics": m},
                "gold": {"nights": 1, "clips": 1, "dropped": 2},
                "trained": {"cough": {"user": 2, "model": 3}, "noise": {"user": 0, "model": 9}},
                "nights": 5,
                "skipped": {"nights": 1, "labels": 0, "clips": 4, "unclassified": 2},
                "beats": False,
            }
        )
        self.assertIn("Candidate c-1 against live l-1", text)
        self.assertIn("Beats the live model: no", text)
        self.assertIn("cough          2 / 3", text)
        self.assertIn("1 clips scored, 2 dropped", text)
        self.assertIn("Left out, unreadable: 1 nights, 0 labels, 4 clips", text)
        self.assertIn("Left out, unclassified on the phone: 2 clips", text)

    def test_says_why_there_is_no_candidate(self):
        text = evaluate.render(
            {
                "candidate": None,
                "reason": "Nothing to train on",
                "nights": 3,
                "examples": {"cough": {"user": 0, "model": 0}},
                "skipped": {"nights": 0, "labels": 0, "clips": 1, "unclassified": 2},
                "beats": False,
            }
        )
        self.assertIn("No candidate: Nothing to train on", text)
        self.assertIn("Nights read: 3", text)
        self.assertIn("cough          0 / 0", text)
        self.assertIn("Left out, unclassified on the phone: 2 clips", text)
