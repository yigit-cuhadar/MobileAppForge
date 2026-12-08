"""Training: a linear head over YAMNet's frozen embeddings.

Each window gets a softmax over the labels; a clip with a kind is learnt
from its best window for that kind (the app keeps a label's highest
confidence across windows), a clip of the other label from every window.
The user's labels weigh 1; labels the phone's model gave, those of the
other label and kinds at or above [WEAK_CONFIDENCE], weigh [WEAK_WEIGHT],
so the many unasked clips count without outvoting the answers. A clip the
phone failed to classify has no label of the model's to learn. Classes are
balanced by their summed weight. Gold-set nights are never trained on."""

import hashlib
import os
import random
import urllib.request

import numpy as np
import torch
from torch import nn

from . import audio
from .config import TrainingError
from .yamnet import EMBEDDING_SIZE, WEIGHTS_SHA256, WEIGHTS_URL, YAMNet

WEAK_WEIGHT = 0.25
WEAK_CONFIDENCE = 0.9
# Minibatch steps, however many clips: enough for a few nights, some
# epochs over many.
_STEPS = 1500
_BATCH = 128


class Classifier(nn.Module):
    """Samples [batch, 15600] to label probabilities [batch, labels]."""

    def __init__(self, backbone, head):
        super().__init__()
        self.backbone, self.head = backbone, head

    def forward(self, samples):
        return torch.softmax(self.head(self.backbone(samples)), dim=-1)


def base_weights(cache):
    """YAMNet's weights, fetched once into [cache] and checked."""
    path = os.path.join(cache, "yamnet.h5")
    if not os.path.exists(path):
        os.makedirs(cache, exist_ok=True)
        urllib.request.urlretrieve(WEIGHTS_URL, path + ".part")
        os.replace(path + ".part", path)
    with open(path, "rb") as f:
        if hashlib.sha256(f.read()).hexdigest() != WEIGHTS_SHA256:
            os.remove(path)
            raise TrainingError("YAMNet's weights do not match their SHA-256")
    return path


def examples(night, config):
    """(clip, label index, weight) of every clip of [night] to learn from,
    and how many clips without the user's label were left out as the phone
    failed to classify them."""
    index = {label: i for i, label in enumerate(config.labels)}
    found, unclassified = [], 0
    for clip in night.clips:
        label = config.aliases.get(clip.label, clip.label)
        if label in index:
            found.append((clip, index[label], 1.0))
            continue
        if clip.unclassified:
            unclassified += 1
            continue
        kind = config.aliases.get(clip.kind, clip.kind)
        if kind == config.other:
            found.append((clip, index[kind], WEAK_WEIGHT))
        elif kind in index and (clip.confidence or 0) >= WEAK_CONFIDENCE:
            found.append((clip, index[kind], WEAK_WEIGHT))
    return found, unclassified


def count(nights, config):
    """What [nights] would teach, per label (user labels and the model's),
    and how many clips the phone failed to classify, without their audio."""
    counts = {label: {"user": 0, "model": 0} for label in config.labels}
    unclassified = 0
    for night in nights:
        found, left_out = examples(night, config)
        unclassified += left_out
        for _, target, weight in found:
            counts[config.labels[target]]["user" if weight == 1.0 else "model"] += 1
    return counts, unclassified


@torch.no_grad()
def embed(backbone, samples):
    """The embeddings [windows, 1024] of one clip's samples."""
    backbone.eval()
    windows = torch.from_numpy(audio.windows(samples))
    return torch.cat([backbone(part) for part in windows.split(64)])


def train_head(embeddings, targets, weights, config, seed=0):
    """A Linear(1024, labels) fit to the clips' window [embeddings]."""
    torch.manual_seed(seed)
    rng = random.Random(seed)
    classes = len(config.labels)
    other = config.labels.index(config.other)
    mass = np.zeros(classes)
    for target, weight in zip(targets, weights, strict=True):
        mass[target] += weight
    balance = np.where(mass > 0, mass.sum() / (classes * np.maximum(mass, 1e-9)), 0.0)
    head = nn.Linear(EMBEDDING_SIZE, classes)
    optimiser = torch.optim.Adam(head.parameters(), lr=1e-3, weight_decay=1e-4)
    scale = torch.tensor(
        [w * float(balance[t]) for t, w in zip(targets, weights, strict=True)], dtype=torch.float32
    )
    target_of = torch.tensor(targets)
    order = list(range(len(embeddings)))
    step = 0
    while step < _STEPS:
        rng.shuffle(order)
        for start in range(0, len(order), _BATCH):
            batch = order[start : start + _BATCH]
            padded = nn.utils.rnn.pad_sequence([embeddings[i] for i in batch], batch_first=True)
            sizes = torch.tensor([len(embeddings[i]) for i in batch])
            valid = torch.arange(padded.shape[1])[None, :] < sizes[:, None]
            target = target_of[batch]
            log_p = torch.log_softmax(head(padded), dim=-1)
            picked = log_p.gather(2, target[:, None, None].expand(-1, padded.shape[1], 1))[..., 0]
            best = picked.masked_fill(~valid, float("-inf")).max(dim=1).values
            mean = (picked * valid).sum(dim=1) / sizes
            loss = -torch.where(target == other, mean, best) * scale[batch]
            optimiser.zero_grad()
            loss.mean().backward()
            optimiser.step()
            step += 1
    return head.eval()


def train(folders, load, gold, config, weights_path, decode=audio.decode):
    """The candidate [Classifier] (None when there was nothing to train
    on), the counts of what it learnt from, per
    label (user labels and the model's), and how many clips it left out:
    `clips` as their audio could not be read, decoded or embedded,
    `unclassified` as the phone failed to classify them. [load] reads a
    night of [folders] (one at a time: a night's segments are some 25 MB),
    None for one it cannot read."""
    backbone = YAMNet().load_keras(weights_path).eval()
    embeddings, targets, weights = [], [], []
    counts = {label: {"user": 0, "model": 0} for label in config.labels}
    skipped = {"clips": 0, "unclassified": 0}
    for folder in folders:
        if folder in gold.nights:
            continue
        night = load(folder)
        if night is None:
            continue
        found, unclassified = examples(night, config)
        skipped["unclassified"] += unclassified
        for clip, target, weight in found:
            try:
                data = night.audio(clip)
                if data is None:
                    continue
                found = embed(backbone, decode(data, os.path.splitext(clip.file)[1]))
            except TrainingError:
                raise
            except Exception:
                # One bad clip never stops a run; the report counts it.
                skipped["clips"] += 1
                continue
            embeddings.append(found)
            targets.append(target)
            weights.append(weight)
            counts[config.labels[target]]["user" if weight == 1.0 else "model"] += 1
    if not embeddings:
        return None, counts, skipped
    head = train_head(embeddings, targets, weights, config)
    for parameter in backbone.parameters():
        parameter.requires_grad_(False)
    return Classifier(backbone, head).eval(), counts, skipped
