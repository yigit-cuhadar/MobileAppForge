import tempfile
import unittest

from forge_sound_training.config import TrainingError
from forge_sound_training.gold import GoldSet
from forge_sound_training.store import LocalStore

from .fixtures import config


class GoldSetTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.store = LocalStore(self.folder.name)
        self.config = config()

    def tearDown(self):
        self.folder.cleanup()

    def test_saves_and_loads(self):
        gold = GoldSet()
        gold.add_night("training/u/d1")
        gold.label("training/u/d1/a.m4a", "cough", self.config)
        gold.save(self.store, self.config)
        loaded = GoldSet.load(self.store, self.config)
        self.assertEqual(loaded.nights, ["training/u/d1"])
        self.assertEqual(loaded.labels, {"training/u/d1/a.m4a": "cough"})

    def test_an_empty_store_has_an_empty_set(self):
        self.assertEqual(GoldSet.load(self.store, self.config), GoldSet())

    def test_only_grows(self):
        gold = GoldSet()
        gold.add_night("training/u/d1")
        gold.label("training/u/d1/a.m4a", "cough", self.config)
        gold.save(self.store, self.config)
        with self.assertRaises(TrainingError):
            GoldSet().save(self.store, self.config)
        gold.label("training/u/d1/a.m4a", "speech", self.config)
        gold.save(self.store, self.config)
        self.assertEqual(
            GoldSet.load(self.store, self.config).labels["training/u/d1/a.m4a"], "speech"
        )

    def test_takes_only_labels_of_its_nights(self):
        gold = GoldSet(["training/u/d1"], {})
        with self.assertRaises(TrainingError):
            gold.label("training/u/d1/a.m4a", "purring", self.config)
        with self.assertRaises(TrainingError):
            gold.label("training/u/d2/a.m4a", "cough", self.config)
