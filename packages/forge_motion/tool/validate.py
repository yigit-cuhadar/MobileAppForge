"""Checks recipes and their kits before anything is shown or shipped.

  python3 validate.py --kits <kits.json> [--rig <rig.npz> ...]
                      [--lines <lines.json>] <recipe.json> ...

Each `--rig` is a body's rig (the .npz Rig reads); the poses are solved on
every one, and without any only the files' shape is checked. `lines.json`
maps a recipe's name to how many mistake lines its exercise has: a recipe
must then be in it, and one in `review` or `approved` must animate every
line or say why not. Without it a recipe's mistakes are its own lines.
Exits 1 when anything is wrong.
"""

import argparse
import os
import sys

import numpy as np

import recipe
from pose import SIDES, Rig, keyed, normalized, on_floor, trunk_rel

REACH = 0.005  # metres a hand or foot may end from its target
FLOOR = -0.001
POSE_KEYS = {"pelvis", "pelvis_rot", "lumbar", "chest", "neck", "head", "clavicle", "hand", "elbow", "foot", "knee", "values"}
POSE_KEYS |= {f"{k}_{side}" for k in ("clavicle", "hand", "elbow", "foot", "knee") for side, _ in SIDES}

parser = argparse.ArgumentParser(description="Checks animation recipes and their kits.")
parser.add_argument("--kits", required=True)
parser.add_argument("--rig", action="append", default=[])
parser.add_argument("--lines")
parser.add_argument("recipes", nargs="+")
args = parser.parse_args()
kits = recipe.load(args.kits)
rigs = {os.path.basename(path).rsplit(".", 1)[0]: Rig(path) for path in args.rig}
line_counts = recipe.load(args.lines) if args.lines else None
problems = []


def check(path):
    name = recipe.name_of(path)

    def bad(text):
        problems.append(f"{name}: {text}")

    if line_counts is not None and name not in line_counts:
        return bad(f"no mistake lines for it in {args.lines}")
    spec = recipe.load(path)
    if spec.get("status") not in recipe.STATUSES:
        bad(f"status is {spec.get('status')!r}")
    if spec.get("status") == "fix" and not spec.get("note"):
        bad("a fix needs the owner's note")
    broken = False
    every_use = spec["gear"] + [use for m in spec["mistakes"] for use in m.get("gear", [])]
    for use in every_use:
        if set(use) - {"kit", "at", "turn"} - set(kits.get(use.get("kit"), {}).get("values", {})):
            bad(f"gear {use} is not a kit with its values: gear is designed in the kits only")
        elif use["kit"] not in kits:
            bad(f"no kit {use['kit']!r}")
        elif spec["status"] in ("review", "approved") and kits[use["kit"]]["status"] != "approved":
            bad(f"kit {use['kit']!r} is not approved yet")
        elif set(kits[use["kit"]].get("cycle", {})) - set(kits[use["kit"]].get("values", {})):
            bad(f"kit {use['kit']!r} cycles values it does not declare")
        else:
            kit = kits[use["kit"]]
            for value in sorted(set(dollars(kit)) - {f"${k}" for k in kit.get("values", {})}):
                bad(f"kit {use['kit']!r}: unknown value {value}")
                broken = True
            for aim in aims(kit):
                if not isinstance(aim["aim"], list) or len(aim["aim"]) != 3 or len(aim.get("at", ())) != 3:
                    bad(f"kit {use['kit']!r}: an aimed point is {{'aim': [from, to, up], 'at': [x, y, z]}}")
                    broken = True
    # A pose value is a number a kit of the recipe declares as a number.
    declared = {
        k
        for use in every_use
        for k, v in kits.get(use["kit"], {}).get("values", {}).items()
        if isinstance(v, (int, float))
    }
    travel = spec.get("travel")
    if travel is not None:
        if len(travel) != 2 or not all(isinstance(v, (int, float)) for v in travel):
            bad(f"travel {travel} is not [x, y] metres")
            broken = True
        elif np.hypot(*travel) < recipe.LEAST_TRAVEL:
            bad(f"travel {travel} is shorter than {recipe.LEAST_TRAVEL} m a loop")
            broken = True
    # The correct form's poses, then each shown mistake's that differ.
    checked = {}
    for i, m in [(None, None)] + [(i, m) for i, m in enumerate(spec["mistakes"]) if m.get("shown", True)]:
        for pose_name, pose in recipe.poses_of(spec, i).items():
            label = f"pose {pose_name!r}" if i is None else f"mistake {m['line']} pose {pose_name!r}"
            if pose_name in checked and checked[pose_name] == pose:
                continue
            checked.setdefault(pose_name, pose)
            if set(pose) - POSE_KEYS:
                bad(f"{label} has unknown fields {sorted(set(pose) - POSE_KEYS)}")
            for value, number in pose.get("values", {}).items():
                if value not in declared or not isinstance(number, (int, float)):
                    bad(f"{label} sets {value!r}, which no kit of the recipe declares as a number")
            for limb in ("hand", "hand_L", "hand_R", "foot", "foot_L", "foot_R"):
                try:
                    trunk_rel(pose.get(limb, {}).get("rel"))
                except ValueError as error:
                    bad(f"{label}: {error}")
                    broken = True
            for hand in ("hand", "hand_L", "hand_R"):
                thumb = pose.get(hand, {}).get("thumb", (0, 0))
                if len(thumb) not in (2, 3) or not all(isinstance(v, (int, float)) for v in thumb):
                    bad(f"{label}: a thumb is [roll, swing, open?] in degrees")
                    broken = True

    seen = [m["line"] for m in spec["mistakes"]]
    lines = line_counts[name] if line_counts is not None else max(seen, default=-1) + 1
    if len(set(seen)) != len(seen) or any(not 0 <= line < lines for line in seen):
        bad(f"mistake lines {seen} do not match the exercise's {lines}")
    if spec["status"] in ("review", "approved") and set(seen) != set(range(lines)):
        bad(f"mistakes {sorted(set(range(lines)) - set(seen))} are neither animated nor marked as not shown")
    for mistake in spec["mistakes"]:
        if mistake.get("shown", True):
            if mistake.get("status") not in recipe.STATUSES or not mistake.get("ring"):
                bad(f"mistake {mistake['line']} needs a status and joints to ring")
        elif not mistake.get("why"):
            bad(f"mistake {mistake['line']} is not shown and does not say why")

    if broken:
        return
    clips = [(None, "correct form", recipe.clip(spec), [])]
    clips += [
        (i, f"mistake {m['line']}", recipe.clip(spec, i), m["ring"])
        for i, m in enumerate(spec["mistakes"])
        if m.get("shown", True)
    ]
    for mistake, label, keys, ring in clips:
        times = [t for t, _ in keys]
        if len(keys) < 2:
            bad(f"{label}: a clip needs two keys")
            continue
        if times[0] != 0 or times != sorted(times):
            bad(f"{label}: keys must start at 0 and run forward")
        if any(b <= a for a, b in zip(times, times[1:])):
            bad(f"{label}: key times must rise")
        uses = [(kits[use["kit"]], use) for use in recipe.uses_of(spec, mistake) if use["kit"] in kits]
        if not ends_where_it_starts(keys, travel, uses):
            bad(f"{label}: keys must end on the first pose" + (", every foot travel further on" if travel else ""))
        # A mover measures from a pose of the clip that a key uses.
        named = {pose for _, pose in recipe.keys_of(spec, mistake)}
        froms = {mover["from"] for kit, _ in uses for mover in kit.get("movers", {}).values() if "from" in mover}
        if froms - named:
            bad(f"{label}: a mover measures from {sorted(froms - named)}, which no key of the clip uses")
            continue
        gear = recipe.gear_of(spec, mistake, kits)

        def moved(t):
            return np.asarray(travel or (0, 0), float) * t / times[-1]

        def at_key(t, pose):
            pose = normalized(pose)
            return on_floor(pose, moved(t)) if travel else pose

        for body, rig in rigs.items():
            if set(ring) - set(rig.bones):
                bad(f"{label}: no joints {sorted(set(ring) - set(rig.bones))}")
            start = normalized(keys[0][1])
            first = (*rig.solve(start), start["values"])
            for k, ((t, pose), (_, measured)) in enumerate(zip(keys, keyed(rig, keys, travel))):
                pose = at_key(t, pose)
                solved = (*rig.solve(pose), pose["values"])
                for limb, miss in rig.missed.items():
                    if miss > REACH:
                        bad(f"{label} at {t}s on {body}: {limb} ends {miss * 100:.1f} cm short of its target")
                # A step starts and ends at the ankles the keys record, in the
                # floor's frame: each must be where its foot was asked to be.
                for foot, target in rig.targets.items():
                    ankle = measured[foot]["ankle"] - (*moved(t), 0)
                    miss = np.linalg.norm(ankle - target)
                    if miss > REACH:
                        bad(f"{label} at {t}s on {body}: {foot}'s recorded ankle is {miss * 100:.1f} cm from its target")
                for piece, (kind, m, _) in enumerate(gear(rig, solved, first)):
                    # The phone carries each piece on from where the first key
                    # puts it, so it must have a size there.
                    size = abs(np.linalg.det(m[:3, :3]))
                    if k == 0 and not size > 1e-12:
                        bad(f"{label} on {body}: gear piece {piece} ({kind}) has no size at the first key")
                    r = 1 if kind == "cyl" else 0.5
                    low = min((m[:3, :3] @ (x, y, z) + m[:3, 3])[2] for x in (-r, r) for y in (-r, r) for z in (-0.5, 0.5))
                    if kind == "box" and low < FLOOR:
                        bad(f"{label} at {t}s: a box of the gear goes {-low * 100:.1f} cm under the floor")
        # A foot that stands does not slide: it may turn on the spot, and it
        # stands somewhere else only after a key that lifts it. With travel
        # the feet are given in the floor's frame, so this holds there.
        poses = [normalized(pose) for _, pose in keys]
        for k in range(1, len(poses)):
            if any(poses[k - 1][f"knee_{side}"] is not None and poses[k][f"knee_{side}"] is None for side, _ in SIDES):
                bad(f"{label}: key {k} steps a foot given in a bone or drops a knee")
        for side, _ in SIDES:
            feet = [normalized(pose)[f"foot_{side}"] for _, pose in keys]
            for here, there in zip(feet, feet[1:]):
                if "at" in here and "at" in there and not np.allclose(here["at"], there["at"]):
                    bad(f"{label}: foot {side} slides from one standing place to another; lift it in a key between")
                if ("at" in here) != ("at" in there) and (here["rel"] is not None or there["rel"] is not None):
                    bad(f"{label}: foot {side} steps to or from a foot given in a bone")


def aims(value):
    """Every aimed point in a kit's pieces and movers."""
    if isinstance(value, dict):
        if "aim" in value:
            yield value
        for v in value.values():
            yield from aims(v)
    elif isinstance(value, list):
        for v in value:
            yield from aims(v)


def dollars(value):
    """Every `"$name"` in a kit's pieces and movers."""
    if isinstance(value, dict):
        for k, v in value.items():
            if k not in ("values", "cycle"):
                yield from dollars(v)
    elif isinstance(value, list):
        for v in value:
            yield from dollars(v)
    elif isinstance(value, str) and value.startswith("$"):
        yield value


def ends_where_it_starts(keys, travel, uses):
    """The last key is the first pose, or, with travel or a kit's cycle, one
    that is the same in the body's frame, with every use's values the same
    or, for a value its kit cycles, whole cycles on. `uses` are the clip's
    (kit, use)."""
    first, last = keys[0][1], keys[-1][1]
    if first is last:
        return not travel
    if not travel and not any(kit.get("cycle") for kit, _ in uses):
        return False
    a, b = normalized(first), normalized(last)
    if travel:
        b = on_floor(b, np.asarray(travel, float))
    given_a, given_b = a.pop("values"), b.pop("values")
    for kit, use in uses:
        base = recipe.use_values(kit, use)
        for name, value in base.items():
            va, vb = given_a.get(name, value), given_b.get(name, value)
            if va == vb:
                continue
            period = kit.get("cycle", {}).get(name)
            if not period or not np.isclose(((vb - va) / period + 0.5) % 1, 0.5):
                return False

    def same(x, y):
        if isinstance(x, dict):
            return set(x) == set(y) and all(same(x[k], y[k]) for k in x)
        if isinstance(x, np.ndarray) and isinstance(y, np.ndarray):
            return x.shape == y.shape and np.allclose(x, y)
        return x == y

    return same(a, b)


for kit_name, kit in kits.items():
    if kit.get("status") not in ("draft", "approved"):
        problems.append(f"kit {kit_name}: status is {kit.get('status')!r}")
for path in args.recipes:
    check(path)
print("\n".join(problems) or f"{len(args.recipes)} recipes hold on {', '.join(rigs) or 'no'} rigs")
sys.exit(1 if problems else 0)
