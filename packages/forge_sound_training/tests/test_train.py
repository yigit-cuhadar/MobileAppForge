import os
import tempfile
import unittest

import torch

from forge_sound_training import train
from forge_sound_training.config import TrainingError
from forge_sound_training.gold import GoldSet
from forge_sound_training.nights import Clip, Night, read_night
from forge_sound_training.store import LocalStore

from .fixtures import config, make_night, random_weights


class ExamplesTest(unittest.TestCase):
    def test_weighs_users_over_the_model(self):
        night = Night(
            "n",
            [
                Clip("n", "a", "snoring", 0.7, "cough"),
                Clip("n", "b", "noise", None, None),
                Clip("n", "c", "speech", 0.95, None),
                Clip("n", "d", "speech", 0.8, None),
                Clip("n", "e", None, None, None),
                Clip("n", "f", "cough", 0.7, "whispering"),
            ],
            b"",
        )
        found = [(c.file, t, w) for c, t, w in train.examples(night, config())]
        self.assertEqual(
            found,
            [
                ("a", 1, 1.0),
                ("b", 3, train.WEAK_WEIGHT),
                ("c", 2, train.WEAK_WEIGHT),
                ("f", 2, 1.0),
            ],
        )


class TrainHeadTest(unittest.TestCase):
    def test_learns_from_a_kinds_best_window_and_every_window_of_noise(self):
        torch.manual_seed(1)
        centres = torch.randn(4, 1024)
        embeddings, targets = [], []
        for target in range(4):
            for _ in range(10):
                windows = centres[3] + 0.1 * torch.randn(3, 1024)
                if target != 3:
                    windows[1] = centres[target] + 0.1 * torch.randn(1024)
                embeddings.append(windows)
                targets.append(target)
        head = train.train_head(embeddings, targets, [1.0] * len(targets), config())
        with torch.no_grad():
            for embedding, target in zip(embeddings, targets, strict=True):
                highest = torch.softmax(head(embedding), -1).max(0).values[:3]
                if target == 3:
                    self.assertLess(float(highest.max()), 0.6)
                else:
                    self.assertEqual(int(highest.argmax()), target)
                    self.assertGreater(float(highest[target]), 0.6)


class TrainTest(unittest.TestCase):
    def test_trains_on_every_night_but_the_gold_sets(self):
        with tempfile.TemporaryDirectory() as root:
            weights = os.path.join(root, "yamnet.h5")
            random_weights(weights)
            make_night(root, "s/training/u/d1", [("snoring", 0.95, None), ("noise", None, "cough")])
            make_night(root, "s/training/u/d2", [("speech", 0.7, "speech")])
            make_night(root, "s/training/u/gold", [("cough", 0.9, "cough")])
            store = LocalStore(os.path.join(root, "s"))
            cfg = config()
            gold = GoldSet(["training/u/gold"], {})
            folders = ["training/u/d1", "training/u/d2", "training/u/gold"]
            classifier, counts = train.train(
                folders, lambda f: read_night(store, cfg, f), gold, cfg, weights
            )
        self.assertEqual(
            counts,
            {
                "snoring": {"user": 0, "model": 1},
                "cough": {"user": 1, "model": 0},
                "speech": {"user": 1, "model": 0},
                "noise": {"user": 0, "model": 0},
            },
        )
        with torch.no_grad():
            p = classifier(torch.zeros(2, 15600))
        self.assertEqual(p.shape, (2, 4))
        torch.testing.assert_close(p.sum(-1), torch.ones(2))

    def test_nothing_to_train_on_fails(self):
        with tempfile.TemporaryDirectory() as root:
            weights = os.path.join(root, "yamnet.h5")
            random_weights(weights)
            with self.assertRaises(TrainingError):
                train.train([], None, GoldSet(), config(), weights)

    def test_refuses_weights_that_are_not_yamnets(self):
        with tempfile.TemporaryDirectory() as cache:
            with open(os.path.join(cache, "yamnet.h5"), "wb") as f:
                f.write(b"not it")
            with self.assertRaises(TrainingError):
                train.base_weights(cache)
            self.assertFalse(os.path.exists(os.path.join(cache, "yamnet.h5")))
