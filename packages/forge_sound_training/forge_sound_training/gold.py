"""The gold set: the nights chosen for it and a label per clip, one JSON
object in the store, `{"nights": [folder, ...], "labels": {clip key:
label}}`. It only grows: a night, once in, stays, and a clip's label can
be corrected but never taken out."""

import json
from dataclasses import dataclass, field

from .config import TrainingError


@dataclass
class GoldSet:
    nights: list = field(default_factory=list)
    labels: dict = field(default_factory=dict)

    @staticmethod
    def load(store, config):
        data = store.read(config.gold)
        if data is None:
            return GoldSet()
        raw = json.loads(data)
        return GoldSet(list(raw.get("nights", [])), dict(raw.get("labels", {})))

    def save(self, store, config):
        """Writes the set over the stored one, which it must contain."""
        stored = GoldSet.load(store, config)
        if not set(stored.nights) <= set(self.nights) or not set(stored.labels) <= set(self.labels):
            raise TrainingError("The gold set only grows")
        body = json.dumps({"nights": self.nights, "labels": self.labels}, indent=1, sort_keys=True)
        store.write(config.gold, body.encode(), "application/json")

    def add_night(self, folder):
        if folder not in self.nights:
            self.nights.append(folder)

    def label(self, key, label, config):
        if label not in config.labels:
            raise TrainingError("Not one of the labels")
        if key.rsplit("/", 1)[0] not in self.nights:
            raise TrainingError("Not a clip of the gold set")
        self.labels[key] = label
