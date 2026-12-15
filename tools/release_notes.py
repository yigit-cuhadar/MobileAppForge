#!/usr/bin/env python3
"""The next release's tag and notes, for .github/workflows/release.yml.

  tools/release_notes.py <notes file>

Writes the notes of every commit since the last tag that changed a package,
the rules or a check apps run:
its merged PR's title and description (the commit's own message when it came
without a PR). Prints `tag=vX.Y.0`, or nothing when there is none. Needs
`gh` and the full history with its tags.
"""

import json
import re
import subprocess
import sys


def run(*args):
    return subprocess.run(args, capture_output=True, text=True, check=True).stdout.strip()


last = run("git", "describe", "--tags", "--abbrev=0", "--match", "v*")
commits = run("git", "log", "--reverse", "--format=%H", f"{last}..HEAD", "--",
              "packages", "AGENTS.md", "tools/docs_check.py",
              "tools/arb_check.py").split()
if not commits:
    sys.exit()

notes = []
for sha in commits:
    pulls = json.loads(run("gh", "api", f"repos/{{owner}}/{{repo}}/commits/{sha}/pulls"))
    merged = [p for p in pulls if p["merge_commit_sha"] == sha]
    if merged:
        title = f"{merged[0]['title']} (#{merged[0]['number']})"
        body = merged[0]["body"] or ""
    else:
        title, _, body = run("git", "log", "-1", "--format=%B", sha).partition("\n")
    body = re.sub(r"(?m)^(🤖 Generated with|Co-Authored-By:).*$", "", body).strip()
    notes.append(f"# {title}\n\n{body}".strip())

with open(sys.argv[1], "w", encoding="utf-8") as f:
    f.write("\n\n".join(notes) + "\n")
major, minor, _ = last[1:].split(".")
print(f"tag=v{major}.{int(minor) + 1}.0")
