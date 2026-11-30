"""Solves recipes on a joints-only rig and writes the answers, so a solver in
another language can be checked against this one.

  python3 golden.py [--check] <rig.json> <kits.json> <out.json> <recipe.json> ...

From the package: python3 tool/golden.py test/fixtures/rig.json
test/fixtures/kits.json test/fixtures/golden.json test/fixtures/recipes/*.json
writes the answers golden_test.dart compares the Dart solver with; --check
compares instead of writing and exits 1 when they differ by more than 1e-5.

For every recipe and clip (the correct form, then each shown mistake) at three
times: per bone the 3x4 matrix that moves a vertex of the body file, and per
gear piece its shape, colour and the 3x4 matrix that places the unit shape (a
cube of side 1, or a cylinder of radius 1 and height 1 along z), all in the
body file's space (y up, facing +z, the file's own unit). A recipe with
travel also gives, per clip, `floor`: {radius of a disc, the unit direction
of travel `ahead`}, and per sample `floor_marks`: [distance ahead of the
disc's centre, half length] of every mark cut to that disc, the same marks
in the same order at every sample (recipe.floor_marks).

A change to the solver here or in Dart changes both and writes golden.json
again; a new field gets a fixture recipe using it.
"""

import json
import sys

import numpy as np

import recipe
from pose import Rig, keyed, pose_at

check = sys.argv[1] == "--check"
rig_path, kits_path, out, *recipes = sys.argv[1 + check :]
rig = Rig(rig_path)
with open(rig_path) as f:
    metres = json.load(f)["metres"]
kit_set = recipe.load(kits_path)
to_file = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
MARKS_RADIUS = 1.0  # metres: the disc the floor marks are cut to here


def in_file(linear, offset, unit=False):
    """A rig-space transform in the file's space: of a vertex of the file, or
    of a unit shape given in metres."""
    linear = to_file @ linear / metres if unit else to_file @ linear @ to_file.T
    return np.hstack([linear, (to_file @ offset / metres)[:, None]]).round(6).tolist()


answers = {}
for path in recipes:
    with open(path) as f:
        spec = json.load(f)
    clips = []
    shown = [None] + [i for i, m in enumerate(spec["mistakes"]) if m.get("shown", True)]
    for mistake in shown:
        gear = recipe.gear_of(spec, mistake, kit_set)
        raw = recipe.clip(spec, mistake)
        keys = keyed(rig, raw, spec.get("travel"))
        first = (*rig.solve(keys[0][1]), keys[0][1]["values"])
        samples = []
        for t in (0.0, round(keys[-1][0] * 0.37, 3), round(keys[-1][0] * 0.71, 3)):
            pose = pose_at(keys, t, spec.get("travel"))
            R, p = rig.solve(pose)
            samples.append(
                {
                    "t": t,
                    "joints": [in_file(R[b], p[b] - R[b] @ rig.heads[b]) for b in rig.bones],
                    "gear": [
                        {"shape": kind, "colour": colour, "matrix": in_file(m[:3, :3], m[:3, 3], unit=True)}
                        for kind, m, colour in gear(rig, (R, p, pose["values"]), first)
                    ],
                }
            )
            if "travel" in spec:
                samples[-1]["floor_marks"] = [
                    [round(d / metres, 6), round(half / metres, 6)]
                    for d, half in recipe.floor_marks(spec, t, keys[-1][0], MARKS_RADIUS)
                ]
        clip = {"mistake": mistake, "duration": keys[-1][0], "samples": samples}
        if "travel" in spec:
            ahead = np.array([*spec["travel"], 0]) / np.linalg.norm(spec["travel"])
            clip["floor"] = {"radius": round(MARKS_RADIUS / metres, 6), "ahead": (to_file @ ahead).round(6).tolist()}
        clips.append(clip)
    answers[path.split("/")[-1][:-5]] = clips


def close(a, b):
    if isinstance(a, dict):
        return isinstance(b, dict) and a.keys() == b.keys() and all(close(a[k], b[k]) for k in a)
    if isinstance(a, list):
        return isinstance(b, list) and len(a) == len(b) and all(close(x, y) for x, y in zip(a, b))
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(a - b) <= 1e-5
    return a == b


if check:
    with open(out) as f:
        same = close(json.loads(json.dumps(answers)), json.load(f))
    print(f"{out}: {'matches' if same else 'differs from'} the Python solver")
    sys.exit(0 if same else 1)
with open(out, "w") as f:
    json.dump(answers, f)
print(f"{out}: {len(answers)} recipes")
