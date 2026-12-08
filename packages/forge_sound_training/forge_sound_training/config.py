"""The app's config: its labels and its store's layout."""

import json
from dataclasses import dataclass


class TrainingError(Exception):
    """A failure whose message is safe to show: it names no user and no
    night. Any other error is shown by its type alone."""


@dataclass(frozen=True)
class Config:
    # The model's labels, as the app's classifier names them.
    labels: tuple
    # The label that means none of the kinds (a noise); also the model's.
    other: str
    # The least confidence that names a kind, as the app decides.
    threshold: float
    # Other classifiers' labels that stand for one of [labels].
    aliases: dict
    # The live model's id when no release is live (the built-in one).
    builtin: str
    # The candidate's id starts with it.
    model_prefix: str
    # The store: the nights' folder, each night's files, the gold set's
    # file and the live release's file.
    nights: str
    segments: str
    manifest: str
    gold: str
    live: str

    @property
    def kinds(self):
        return tuple(label for label in self.labels if label != self.other)

    @staticmethod
    def load(path):
        with open(path, encoding="utf-8") as f:
            raw = json.load(f)
        layout = raw["layout"]
        config = Config(
            labels=tuple(raw["labels"]),
            other=raw["other"],
            threshold=float(raw["threshold"]),
            aliases=dict(raw.get("aliases", {})),
            builtin=raw["builtin"],
            model_prefix=raw["modelPrefix"],
            nights=layout["nights"],
            segments=layout["segments"],
            manifest=layout["manifest"],
            gold=layout["gold"],
            live=layout["live"],
        )
        if config.other not in config.labels:
            raise TrainingError("other must be one of labels")
        return config
