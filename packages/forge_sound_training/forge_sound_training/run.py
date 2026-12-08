"""One training run: train a candidate on the store's nights, export it,
and compare it with the live model on the gold set.

What it writes to [out] is all that may leave a public CI job: the two
model files and the report (`report.json`, `report.txt`), which hold
counts and scores, never a user, a night or audio."""

import hashlib
import json
import os
import tempfile
from datetime import UTC, datetime

from . import evaluate, export, train
from .config import TrainingError
from .gold import GoldSet
from .nights import night_folders, read_night


def run(config, store, out, weights, analysis=None, now=None):
    """The report, as written to [out]; [weights] is YAMNet's file
    (`train.base_weights`). [analysis] runs SoundAnalysis
    (`evaluate.SoundAnalysis`), made here when not given. Without a gold
    set to compare on, or anything to train on, no model is made: the
    report says why (`candidate` null, `reason`) with what was read."""
    os.makedirs(out, exist_ok=True)
    folders = night_folders(store, config)
    gold = GoldSet.load(store, config)
    skipped = {"nights": 0, "labels": 0, "clips": 0, "unclassified": 0}
    read = []

    def load(folder):
        night = read_night(store, config, folder)
        if night is None:
            skipped["nights"] += 1
        else:
            skipped["labels"] += night.bad_labels
            skipped["clips"] += night.bad_clips
            if folder not in gold.nights:
                read.append(folder)
        return night

    if not gold.nights:
        nights = [n for n in (load(f) for f in folders) if n is not None]
        examples, skipped["unclassified"] = train.count(nights, config)
        return _write(out, _no_model("No gold set to compare on", len(read), examples, skipped))
    classifier, trained, unusable = train.train(folders, load, gold, config, weights)
    skipped["clips"] += unusable["clips"]
    skipped["unclassified"] = unusable["unclassified"]
    if classifier is None:
        return _write(out, _no_model("Nothing to train on", len(read), trained, skipped))
    stamp = (now or datetime.now(UTC)).strftime("%Y%m%d%H%M")
    model_id = f"{config.model_prefix}-{stamp}"
    core_ml = os.path.join(out, model_id + ".mlmodel")
    export.core_ml(classifier, config.labels, model_id, core_ml)
    export.tflite(classifier, os.path.join(out, model_id + ".tflite"))

    with tempfile.TemporaryDirectory() as folder:
        analysis = analysis or evaluate.SoundAnalysis(folder)
        live_id, live_model = _live(store, config, folder)
        gold_nights = [n for n in (load(f) for f in folders if f in gold.nights) if n is not None]
        scores = evaluate.compare(
            gold_nights, gold, config, {"live": live_model, "candidate": core_ml}, analysis
        )
    candidate, live = scores["models"]["candidate"], scores["models"]["live"]
    return _write(
        out,
        {
            "candidate": {
                "id": model_id,
                "file": os.path.basename(core_ml),
                "sha256": _sha256(core_ml),
                "metrics": candidate,
            },
            "live": {"id": live_id, "metrics": live},
            "gold": {
                "nights": len(gold_nights),
                "clips": scores["clips"],
                "dropped": scores["dropped"],
            },
            "nights": len(read),
            "trained": trained,
            "skipped": skipped,
            "beats": scores["clips"] > 0 and candidate["macroF1"] > live["macroF1"],
        },
    )


def _no_model(reason, nights, examples, skipped):
    return {
        "candidate": None,
        "reason": reason,
        "nights": nights,
        "examples": examples,
        "skipped": skipped,
        "beats": False,
    }


def _write(out, report):
    with open(os.path.join(out, "report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent=1)
    with open(os.path.join(out, "report.txt"), "w", encoding="utf-8") as f:
        f.write(evaluate.render(report))
    return report


def _live(store, config, folder):
    """The live model's id and `.mlmodel` path (None for the built-in),
    from the release the app's ship step records in the store."""
    data = store.read(config.live)
    if data is None:
        return config.builtin, None
    release = json.loads(data)
    path = os.path.join(folder, "live.mlmodel")
    with open(path, "wb") as f:
        f.write(store.read(release["object"]))
    if _sha256(path) != release["sha256"]:
        raise TrainingError("The live model does not match its SHA-256")
    return release["id"], path


def _sha256(path):
    with open(path, "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()
