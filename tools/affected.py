#!/usr/bin/env python3
"""Names what a change needs checked, for CI and for a local run.

  tools/affected.py <base commit>    e.g. HEAD^1 in a PR's merge commit,
                                     $(git merge-base origin/main HEAD) locally
  tools/affected.py --all

Prints `key=value` lines for $GITHUB_OUTPUT:
- packages: the changed packages and every package that depends on one of
  them, for tools/check.sh (forge_sound_training is left out: it needs its
  own Python);
- sound, template, widgetbook: true when forge_sound_training, the
  scaffold or the forge_ui catalog is affected.

A change to the checks themselves affects everything.
"""

import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGES = os.path.join(ROOT, "packages")
EVERYTHING = ("tools/check.sh", "tools/affected.py", "analysis_options.yaml",
              ".github/workflows/ci.yml")


def dependencies(name):
    pubspec = os.path.join(PACKAGES, name, "pubspec.yaml")
    if not os.path.exists(pubspec):
        return set()
    with open(pubspec, encoding="utf-8") as f:
        return set(re.findall(r"^  (forge_\w+):", f.read(), re.M))


def affected(changed, names):
    """The names among [changed] files' packages, and their dependents."""
    if any(f in EVERYTHING for f in changed):
        return set(names)
    hit = {f.split("/")[1] for f in changed if f.startswith("packages/")} & set(names)
    while True:
        more = {n for n in names if n not in hit and dependencies(n) & hit}
        if not more:
            return hit
        hit |= more


def main():
    names = sorted(n for n in os.listdir(PACKAGES) if n.startswith("forge_"))
    if sys.argv[1] == "--all":
        changed = list(EVERYTHING)
    else:
        changed = subprocess.run(
            ["git", "-C", ROOT, "diff", "--name-only", sys.argv[1], "HEAD"],
            capture_output=True, text=True, check=True).stdout.splitlines()
    everything = any(f in EVERYTHING for f in changed)
    hit = affected(changed, names)

    def touches(*prefixes):
        return everything or any(f.startswith(prefixes) for f in changed)

    with open(os.path.join(ROOT, "tools/new_app.sh"), encoding="utf-8") as f:
        scaffolded = set(re.findall(r"forge_\w+", f.read()))
    print("packages=" + " ".join(sorted(hit - {"forge_sound_training"})))
    print("sound=" + str("forge_sound_training" in hit).lower())
    print("template=" + str(touches("template/", "tools/new_app.sh")
                            or bool(hit & scaffolded)).lower())
    print("widgetbook=" + str(touches("widgetbook/") or "forge_ui" in hit).lower())


main()
