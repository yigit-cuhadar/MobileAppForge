"""Synthetic nights in a local store laid out like a training bucket."""

import gzip
import io
import json
import os
import tempfile
import zipfile
from datetime import UTC, datetime, timedelta

import h5py
import numpy as np
import torch

from forge_sound_training.audio import write_wav
from forge_sound_training.config import Config
from forge_sound_training.yamnet import SAMPLE_RATE, YAMNet

CONFIG = {
    "labels": ["snoring", "cough", "speech", "noise"],
    "other": "noise",
    "threshold": 0.6,
    "aliases": {"whispering": "speech"},
    "builtin": "builtin-v1",
    "modelPrefix": "test-sound",
    "layout": {
        "nights": "training/",
        "segments": "segments.zip",
        "manifest": "night.json.gz",
        "gold": "gold/labels.json",
        "live": "live/release.json",
    },
}


def config():
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
        json.dump(CONFIG, f)
    try:
        return Config.load(f.name)
    finally:
        os.remove(f.name)


def sound(kind, seconds=2.0, seed=0):
    """A clip a small model can tell apart: snoring a low hum, cough a
    burst of noise, speech a high tone, noise near silence."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(SAMPLE_RATE * seconds)) / SAMPLE_RATE
    if kind == "snoring":
        x = 0.5 * np.sin(2 * np.pi * 110 * t)
    elif kind == "cough":
        x = 0.5 * rng.standard_normal(len(t))
    elif kind == "speech":
        x = 0.5 * np.sin(2 * np.pi * 2500 * t)
    else:
        x = 0.001 * rng.standard_normal(len(t))
    return x.astype(np.float32)


def make_night(root, folder, sounds, started=None, segments=True, unclassified=()):
    """Writes a night: [sounds] are (kind the model gave, its confidence,
    the user's label or None), one segment each, two minutes apart; those
    at the indices in [unclassified] failed to classify on the phone."""
    started = started or datetime(2026, 12, 6, 23, 0, tzinfo=UTC)
    lines = [{"type": "start", "startedAt": started.isoformat(timespec="milliseconds")}]
    manifest_sounds = []
    archive = io.BytesIO()
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_STORED) as z:
        for i, (kind, confidence, label) in enumerate(sounds):
            at = 60.0 + 120 * i + 0.3
            file = f"night-s{i + 1:04d}.wav"
            lines.append({"type": "sound", "at": at, "seconds": 2.0, "peak": -20.0, "file": file})
            lines.append(
                {
                    "type": "event",
                    "at": at,
                    "kind": kind,
                    "label": None if kind == "noise" else kind,
                    "confidence": confidence,
                    "clip": file,
                    "model": "builtin-v1",
                }
                | ({"unclassified": True} if i in unclassified else {})
            )
            when = started + timedelta(seconds=at, milliseconds=23)
            manifest_sounds.append(
                {"id": f"e{i:03d}", "at": when.isoformat().replace("+00:00", "Z"), "label": label}
            )
            with tempfile.TemporaryDirectory() as tmp:
                path = os.path.join(tmp, file)
                write_wav(path, sound(label or kind, seed=i))
                z.write(path, file)
    log = "".join(json.dumps(line) + "\n" for line in lines)
    manifest = {"version": 1, "log": log, "sounds": manifest_sounds}
    folder_path = os.path.join(root, folder)
    os.makedirs(folder_path, exist_ok=True)
    with open(os.path.join(folder_path, "night.json.gz"), "wb") as f:
        f.write(gzip.compress(json.dumps(manifest).encode()))
    if segments:
        with open(os.path.join(folder_path, "segments.zip"), "wb") as f:
            f.write(archive.getvalue())


def save_keras(model, path):
    """Writes [model]'s weights as Google's yamnet.h5 lays them out."""
    names = ["layer1/conv"]
    for i in range(2, 15):
        names += [f"layer{i}/depthwise_conv", f"layer{i}/pointwise_conv"]
    with h5py.File(path, "w") as f:

        def put(layer, weight, value):
            f.create_dataset(f"{layer}/{layer}/{weight}:0", data=value.detach().numpy())

        for module, name in zip(model.layers, names, strict=True):
            kernel = module.conv.weight
            if "depthwise" in name:
                put(name, "depthwise_kernel", kernel.permute(2, 3, 0, 1))
            else:
                put(name, "kernel", kernel.permute(2, 3, 1, 0))
            put(name + "/bn", "beta", module.bn.bias)
            put(name + "/bn", "moving_mean", module.bn.running_mean)
            put(name + "/bn", "moving_variance", module.bn.running_var)


def random_weights(path, seed=0):
    torch.manual_seed(seed)
    model = YAMNet()
    for module in model.layers:
        module.bn.bias.data.uniform_(-0.1, 0.1)
        module.bn.running_mean.uniform_(-0.1, 0.1)
        module.bn.running_var.uniform_(0.5, 1.5)
    save_keras(model, path)
    return model
