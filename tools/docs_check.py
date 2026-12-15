#!/usr/bin/env python3
"""Checks that a repo's agent docs still match the repo.

  tools/docs_check.py [<repo root>] [--rules <the forge's AGENTS.md>]

Reads the docs agents work from (AGENTS.md, SPEC.md, spec/, README.md,
workflow/, design/decisions.md, .claude/agents/, template/) and fails on:
- a backticked path whose first folder exists in the repo but which does
  not, unless git ignores it (a rename or deletion the docs missed);
- a section reference such as `Feature notes › Workout` or
  `workflow/build.md › Changing a Forge package` whose parts are not a
  heading or a bold label of that file (the first part is a `##` heading of
  the file, or a file name);
- a doc over its size limit (LIMITS): agents read these whole, so what is
  settled is cut from them;
- a `.md` file in git that the Markdown table of the forge's AGENTS.md does
  not list (`--rules`, else this forge's own);
- in the forge, a package under packages/ that README.md does not name, or
  whose main file (`lib/<package>.dart`, `src/index.ts`) does not open with
  a doc comment of at least 8 lines: what it gives an app, how an app wires
  it up, its main pieces and any setup outside the code.
"""

import fnmatch
import glob
import os
import re
import subprocess
import sys

args = sys.argv[1:]
RULES = None
if "--rules" in args:
    i = args.index("--rules")
    RULES = args[i + 1]
    del args[i:i + 2]
ROOT = os.path.abspath(args[0] if args else ".")
# CI pipes this script in and passes --rules; run as a file, it sits in the forge.
RULES = RULES or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "AGENTS.md")
DOCS = ["AGENTS.md", "SPEC.md", "README.md", "design/decisions.md",
        "template/AGENTS.md", "template/SPEC.md"]
DOCS += sorted(glob.glob("spec/*.md", root_dir=ROOT))
DOCS += sorted(glob.glob("workflow/*.md", root_dir=ROOT))
DOCS += sorted(glob.glob(".claude/agents/*.md", root_dir=ROOT))
# Words: a file, or one `##` section of it.
LIMITS = [("AGENTS.md", None, 2300), ("SPEC.md", None, 5000),
          ("SPEC.md", "Now", 400), ("spec/*.md", None, 4000)]
SKIP_PATH = re.compile(r"[\s<>*{}…$|\"'=]|\.\.\.")
errors = []


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def flat(text):
    return re.sub(r"\n[ \t]*", " ", text)


def names(text):
    """Headings and bold bullet labels, lower-cased."""
    found = [m.group(1).strip() for m in re.finditer(r"^#+\s+(.+)$", text, re.M)]
    found += [m.group(1).strip() for m in
              re.finditer(r"^\s*(?:[-*]|\d+\.)\s+\*\*(.+?)\*\*", text, re.M)]
    return [n.lower() for n in found]


def top_headings(text):
    return [m.group(1).strip() for m in re.finditer(r"^##\s+(.+)$", text, re.M)]


def ignored(path):
    """Build output and other gitignored paths exist only after a build."""
    return subprocess.run(["git", "-C", ROOT, "check-ignore", "-q", path]).returncode == 0


def markdown_row(text, pos):
    """Inside the Markdown table, whose paths are patterns for any repo."""
    head = text.rfind("| Markdown file |", 0, pos)
    return head != -1 and "\n\n" not in text[head:pos]


def check_paths(rel, text):
    tops = {e for e in os.listdir(ROOT) if not e.startswith(".git")}
    for m in re.finditer(r"`([^`\n]+)`", text):
        token = m.group(1).rstrip("/.,:")
        token = re.sub(r":\d+$", "", token)
        if "/" not in token or SKIP_PATH.search(token) or "://" in token:
            continue
        if token.split("/")[0] not in tops:
            continue
        if rel == "AGENTS.md" and markdown_row(text, m.start()):
            continue
        # A branch name, or a path in the forge written from an app.
        if re.search(r"(branch|forge's)\s+$", text[max(0, m.start() - 12):m.start()]):
            continue
        if glob.glob(os.path.join(ROOT, token)) or ignored(token):
            continue
        errors.append(f"{rel}: `{token}` does not exist")


def check_refs(rel, text):
    line = flat(text)
    for m in re.finditer(r" › ", line):
        before = line[max(0, m.start() - 80):m.start()]
        fm = re.search(r"`?([\w./-]+\.md)`?$", before)
        if fm:
            target = fm.group(1)
            path = os.path.join(ROOT, target)
            if not os.path.exists(path):
                continue
            target_text = read(target)
        else:
            if not any(before.endswith(h) for h in top_headings(text)):
                continue
            target, target_text = rel, text
        known = names(target_text)
        for part in line[m.end():].split(" › "):
            seg = re.split(r"[.;:()]", part)[0].strip()
            if not any(seg.lower().startswith(k) for k in known):
                errors.append(f"{rel}: '{seg[:60]}' is not a section of {target}")
                break
            if seg != part.strip():
                break


def header_lines(text):
    count = 0
    for line in text.splitlines():
        if re.match(r"\s*(///|/\*\*|\*)", line):
            count += 1
        else:
            break
    return count


def check_size(rel, text):
    for pattern, section, limit in LIMITS:
        if not fnmatch.fnmatch(rel, pattern):
            continue
        part = text
        if section:
            found = re.search(rf"^## {section}$(.*?)(?=^## |\Z)", text, re.M | re.S)
            part = found.group(1) if found else ""
        words = len(part.split())
        if words > limit:
            where = f"{rel} › {section}" if section else rel
            errors.append(f"{where}: {words} words, over its limit of {limit};"
                          " cut what is settled")


for rel in DOCS:
    if not os.path.exists(os.path.join(ROOT, rel)):
        continue
    text = read(rel)
    check_paths(rel, text)
    check_refs(rel, text)
    check_size(rel, text)

if os.path.isdir(os.path.join(ROOT, "packages")) and os.path.exists(os.path.join(ROOT, "README.md")):
    readme = read("README.md")
    for pkg in sorted(os.listdir(os.path.join(ROOT, "packages"))):
        if not pkg.startswith("forge_"):
            continue
        if f"`{pkg}`" not in readme:
            errors.append(f"README.md: package `{pkg}` is not named")
        for main in (f"packages/{pkg}/lib/{pkg}.dart", f"packages/{pkg}/src/index.ts"):
            if os.path.exists(os.path.join(ROOT, main)):
                if header_lines(read(main)) < 8:
                    errors.append(f"{main}: the package doc comment has under 8 lines")
                break

def allowed_markdown():
    """The first column of the table headed `| Markdown file |`."""
    with open(RULES, encoding="utf-8") as f:
        lines = f.read().splitlines()
    start = next(i for i, l in enumerate(lines) if l.strip().startswith("| Markdown file |"))
    patterns = []
    for line in lines[start + 2:]:
        if not line.strip().startswith("|"):
            break
        patterns += re.findall(r"`([^`]+)`", line.split("|")[1])
    return patterns


patterns = allowed_markdown()
tracked = subprocess.run(["git", "-C", ROOT, "ls-files", "*.md"], capture_output=True,
                         text=True, check=True).stdout.split()
for md in tracked:
    if not any(fnmatch.fnmatch(md, p) for p in patterns):
        errors.append(f"{md}: not a Markdown file AGENTS.md allows")

errors = list(dict.fromkeys(errors))
for e in errors:
    print(e)
sys.exit(1 if errors else 0)
