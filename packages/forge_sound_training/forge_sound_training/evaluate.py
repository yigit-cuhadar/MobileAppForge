"""The gold set's verdict: each model's label per clip, decided as the app
decides, and per-class precision, recall and F1. Models run through
SoundAnalysis (`classify.swift`), as on the phone, so this needs macOS."""

import json
import os
import shutil
import subprocess
import tempfile

from .config import TrainingError

_SWIFT = os.path.join(os.path.dirname(__file__), "classify.swift")


def decide(confidences, config):
    """The label the app gives a clip: the kind with the highest confidence
    if it reaches the threshold (ties to the smaller label, as the app),
    else the other label."""
    best = None
    for label, confidence in confidences.items():
        kind = config.aliases.get(label, label)
        if kind not in config.kinds:
            continue
        if best is None or confidence > best[0] or (confidence == best[0] and label < best[1]):
            best = (confidence, label, kind)
    if best is None or best[0] < config.threshold:
        return config.other
    return best[2]


def metrics(truth, predicted, labels):
    """Per label: precision, recall, F1 and how many clips have it; then
    the mean F1 over labels with clips, and accuracy."""
    classes = {}
    for label in labels:
        hits = sum(t == label and p == label for t, p in zip(truth, predicted, strict=True))
        chosen = sum(p == label for p in predicted)
        support = sum(t == label for t in truth)
        precision = hits / chosen if chosen else 0.0
        recall = hits / support if support else 0.0
        f1 = 2 * precision * recall / (precision + recall) if precision + recall else 0.0
        classes[label] = {
            "precision": round(precision, 4),
            "recall": round(recall, 4),
            "f1": round(f1, 4),
            "support": support,
        }
    present = [c["f1"] for c in classes.values() if c["support"]]
    correct = sum(t == p for t, p in zip(truth, predicted, strict=True))
    return {
        "classes": classes,
        "macroF1": round(sum(present) / len(present), 4) if present else 0.0,
        "accuracy": round(correct / len(truth), 4) if truth else 0.0,
    }


class SoundAnalysis:
    """classify.swift, compiled once."""

    def __init__(self, folder):
        if not shutil.which("xcrun"):
            raise TrainingError("The comparison runs SoundAnalysis: it needs macOS with Xcode")
        self.tool = os.path.join(folder, "classify")
        result = subprocess.run(
            ["xcrun", "swiftc", "-O", _SWIFT, "-o", self.tool], capture_output=True, text=True
        )
        if result.returncode != 0:
            raise TrainingError("classify.swift did not compile:\n" + result.stderr)

    def confidences(self, model, paths):
        """Each path's confidences by label with [model], a `.mlmodel` path
        or None for Apple's built-in classifier; None for a file it could
        not classify."""
        result = subprocess.run(
            [self.tool, model or "builtin"],
            input="\n".join(paths) + "\n",
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise TrainingError("SoundAnalysis could not load the model")
        return json.loads(result.stdout)


def gold_clips(nights, gold):
    """(night, clip, label) of every labelled clip of the gold set."""
    found = []
    for night in nights:
        if night.folder not in gold.nights:
            continue
        for clip in night.clips:
            label = gold.labels.get(clip.key)
            if label is not None:
                found.append((night, clip, label))
    return found


def compare(nights, gold, config, models, analysis):
    """Each of [models] ({name: `.mlmodel` path or None for the built-in})
    scored on the same clips: the gold set's labelled clips with audio
    that every model classified. `{"models": {name: metrics}, "clips": n,
    "dropped": n}`, dropped counting the clips left out as a model could
    not classify them or their audio could not be read."""
    with tempfile.TemporaryDirectory() as folder:
        paths, truth, dropped = [], [], 0
        for i, (night, clip, label) in enumerate(gold_clips(nights, gold)):
            try:
                data = night.audio(clip)
            except Exception:
                dropped += 1
                continue
            if data is None:
                continue
            path = os.path.join(folder, f"{i}{os.path.splitext(clip.file)[1]}")
            with open(path, "wb") as f:
                f.write(data)
            paths.append(path)
            truth.append(label)
        found = {
            name: analysis.confidences(model, paths) if paths else []
            for name, model in models.items()
        }
    scored = [i for i in range(len(paths)) if all(found[name][i] is not None for name in models)]
    labels = [truth[i] for i in scored]
    return {
        "models": {
            name: metrics(labels, [decide(found[name][i], config) for i in scored], config.labels)
            for name in models
        },
        "clips": len(scored),
        "dropped": dropped + len(paths) - len(scored),
    }


def render(report):
    """The report as plain text: counts and scores only."""
    if report["candidate"] is None:
        lines = [
            f"No candidate: {report['reason']}",
            f"Nights read: {report['nights']}",
            "",
            "Would train on (user labels / model labels):",
        ]
        return "\n".join(lines + _counts(report["examples"], report["skipped"])) + "\n"
    lines = [
        f"Candidate {report['candidate']['id']} against live {report['live']['id']}",
        f"Gold set: {report['gold']['nights']} nights, {report['gold']['clips']} clips scored,"
        f" {report['gold']['dropped']} dropped (not classified by both models or unreadable)",
        "",
        f"{'label':<12}{'support':>8}{'P live':>9}{'P cand':>9}{'R live':>9}{'R cand':>9}"
        f"{'F1 live':>9}{'F1 cand':>9}",
    ]
    live, candidate = report["live"]["metrics"], report["candidate"]["metrics"]
    for label, c in candidate["classes"].items():
        before = live["classes"][label]
        lines.append(
            f"{label:<12}{c['support']:>8}{before['precision']:>9.2f}{c['precision']:>9.2f}"
            f"{before['recall']:>9.2f}{c['recall']:>9.2f}{before['f1']:>9.2f}{c['f1']:>9.2f}"
        )
    lines += [
        "",
        f"Macro F1: {live['macroF1']:.3f} live, {candidate['macroF1']:.3f} candidate",
        f"Beats the live model: {'yes' if report['beats'] else 'no'}",
        "",
        f"Nights read: {report['nights']}",
        "Trained on (user labels / model labels):",
    ]
    return "\n".join(lines + _counts(report["trained"], report["skipped"])) + "\n"


def _counts(counts, skipped):
    lines = [
        f"  {label:<10}{count['user']:>6} / {count['model']}" for label, count in counts.items()
    ]
    return lines + [
        "",
        f"Left out, unreadable: {skipped['nights']} nights, {skipped['labels']} labels,"
        f" {skipped['clips']} clips",
        f"Left out, unclassified on the phone: {skipped['unclassified']} clips",
    ]
