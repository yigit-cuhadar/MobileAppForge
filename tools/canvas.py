#!/usr/bin/env python3
"""Builds a canvas: drawings the owner picks from on the page itself.

  tools/canvas.py build <page.html>
  tools/canvas.py pick <page.html> '<the owner's line>'

`build` puts tools/canvas/canvas.css and canvas.js into the page, replacing
the ones it put there before, so the page stays one file that opens anywhere.
They give it its look, a radio and a note per row, and the bar that copies
the answers as one line: `AB1 B · AB2 A "note" · AB3 "only a note"`.
`pick` writes such a line into the page, which shows it from then on, and
builds it; a row in the line loses its earlier answer, note included, and
the others keep theirs. Both write nothing when something is wrong with the page or the
line.

The page is the drawings and the rows around them:

  <div class="cv-page">
    <header><h1>Title</h1><p>What the page is about.</p></header>
    <section data-row="AB1">
      <h2>Short question?</h2><p>What differs and why it is a decision.</p>
      <div class="cv-cols">
        <div class="cv-col" data-option="Şimdi"><h3>Name</h3><p>Note</p>…</div>
        <div class="cv-col" data-option="A" data-rec><h3>…</h3><p>…</p>…</div>
        <div class="cv-col"><h3>A drawing that is no option</h3>…</div>
      </div>
    </section>
  </div>

Its own <style> comes after the shared one and wins. Every row needs a code
of its own (capital letters, a number, maybe a small letter), at least two
options and exactly one of them recommended (`data-rec`).
"""

import html
import os
import re
import sys
from html.parser import HTMLParser

SOURCE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "canvas")
CODE = re.compile(r"[A-Z]+\d+[a-z]?")
OPTION = re.compile(r"[^\s\"“”·,;]+")
# One answer of the line. The page writes straight quotes; a chat app or a
# phone's keyboard may have turned them.
ANSWER = re.compile(
    r"\s*(?P<code>[^\W\d_]+\d+[^\W\d_]?)(?!\w)"
    r"(?:\s+(?P<option>[^\s\"“”·,;]+))?"
    r"(?:\s*[\"“”](?P<note>[^\"“”]*)[\"“”])?"
    r"\s*(?:[·,;]\s*|$|(?<=\s))"
)
# A formatter or a browser's Save as writes a bare attribute with an empty value.
BLOCK = re.compile(r"<(style|script) data-canvas(?:=\"\")?>.*?</\1>\n?", re.S)


class CanvasError(Exception):
    """What is wrong, one problem per line."""


class _Rows(HTMLParser):
    """The rows and options of a page, with where their tags stand."""

    def __init__(self, page):
        super().__init__()
        self.rows = []
        self.problems = []
        self._lines = [0]
        for line in page.split("\n"):
            self._lines.append(self._lines[-1] + len(line) + 1)
        self.feed(page)
        self.close()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        line, column = self.getpos()
        at = {"start": self._lines[line - 1] + column, "tag": self.get_starttag_text()}
        if "data-row" in attrs:
            self.rows.append({**at, "code": attrs["data-row"] or "", "options": []})
        elif "data-option" in attrs:
            if not self.rows:
                self.problems.append(f"line {line}: an option before the first row")
                return
            self.rows[-1]["options"].append(
                {**at, "name": attrs["data-option"] or "", "rec": "data-rec" in attrs}
            )


def _same(text):
    """[text] for comparing: a hand-typed ŞİMDİ or şimdi is Şimdi."""
    return text.replace("İ", "i").replace("I", "i").replace("ı", "i").casefold()


def _read(page):
    """The rows of [page]; raises a [CanvasError] naming every problem."""
    parsed = _Rows(page)
    problems = parsed.problems
    seen = set()
    for number, row in enumerate(parsed.rows, 1):
        code, options = row["code"], row["options"]
        name = code or f"row {number}"
        if not CODE.fullmatch(code):
            problems.append(f"{name}: its data-row is no code such as AB1")
        elif _same(code) in seen:
            problems.append(f"{code}: used by two rows")
        seen.add(_same(code))
        names = [_same(option["name"]) for option in options]
        if len(names) < 2:
            problems.append(f"{name}: fewer than two options")
        if len(set(names)) < len(names):
            problems.append(f"{name}: two options with one name")
        for option in options:
            if not OPTION.fullmatch(option["name"]):
                problems.append(f"{name}: option “{option['name']}” is not one word")
        recommended = sum(option["rec"] for option in options)
        if recommended != 1:
            problems.append(f"{name}: {recommended} recommended options, not one")
    if not parsed.rows and not problems:
        problems.append("no row (data-row) on the page")
    if problems:
        raise CanvasError("\n".join(problems))
    return parsed.rows


def _source(name):
    with open(os.path.join(SOURCE, name), encoding="utf-8") as file:
        return file.read()


def build(page):
    """[page] with the shared look and the picking bar in it."""
    page = BLOCK.sub("", page)
    _read(page)
    head = re.search(r"</head\s*>", page, re.I)
    # Not found in page.lower(): "İ" is two characters there.
    body = max((match.start() for match in re.finditer("</body", page, re.I)), default=-1)
    if head is None or body < 0:
        raise CanvasError("the page needs a </head> and a </body>")
    # Before the page's own styles, so those win.
    style = re.compile(r"<style\b", re.I).search(page, 0, head.start())
    at = (style or head).start()
    return (
        f"{page[:at]}<style data-canvas>\n{_source('canvas.css')}</style>\n"
        f"{page[at:body]}<script data-canvas>\n{_source('canvas.js')}</script>\n"
        f"{page[body:]}"
    )


def parse(line, rows):
    """The answers in [line], `{code: (option or None, note)}`."""
    codes = {_same(row["code"]): row for row in rows}
    answers = {}
    at = 0
    line = line.strip()
    while at < len(line):
        match = ANSWER.match(line, at)
        if match is None or match.end() == at:
            raise CanvasError(f"not understood from here: {line[at:]}")
        at = match.end()
        row = codes.get(_same(match["code"]))
        if row is None:
            raise CanvasError(f"{match['code']}: no such row on the page")
        code, option, note = row["code"], match["option"], (match["note"] or "").strip()
        if code in answers:
            raise CanvasError(f"{code}: answered twice")
        if option is None and not note:
            raise CanvasError(f"{code}: neither an option nor a note")
        if option is not None:
            names = {_same(o["name"]): o["name"] for o in row["options"]}
            if _same(option) not in names:
                raise CanvasError(f"{code}: no option {option}, only {', '.join(names.values())}")
            option = names[_same(option)]
        answers[code] = (option, note)
    if not answers:
        raise CanvasError("the line holds no answer")
    return answers


def _with(tag, name, value):
    """The start tag [tag] with attribute [name] set, or without it."""
    tag = re.sub(rf"\s{name}(?:=(?:\"[^\"]*\"|'[^']*'|[^\s>]+))?(?=[\s/>])", "", tag)
    if value is None:
        return tag
    end = re.match(r"<[^\s/>]+", tag).end()
    text = f' {name}="{html.escape(value)}"' if value else f" {name}"
    return tag[:end] + text + tag[end:]


def pick(page, line):
    """[page] with the answers of [line] marked; its other rows stay."""
    page = BLOCK.sub("", page)
    rows = _read(page)
    answers = parse(line, rows)
    edits = []
    for row in rows:
        if row["code"] not in answers:
            continue
        chosen, note = answers[row["code"]]
        edits.append((row, _with(row["tag"], "data-note", note or None)))
        for option in row["options"]:
            value = "" if option["name"] == chosen else None
            edits.append((option, _with(option["tag"], "data-pick", value)))
    for at, tag in sorted(edits, key=lambda edit: -edit[0]["start"]):
        page = page[: at["start"]] + tag + page[at["start"] + len(at["tag"]) :]
    return build(page)


def _summary(page):
    """Every row with its options, the recommended one and the pick."""
    for row in _read(BLOCK.sub("", page)):
        names = [o["name"] + (" (recommended)" if o["rec"] else "") for o in row["options"]]
        picked = [o["name"] for o in row["options"] if re.search(r"\sdata-pick(?=[\s/>=])", o["tag"])]
        note = " and a note" if re.search(r"\sdata-note=", row["tag"]) else ""
        yield f"{row['code']}: {', '.join(names)} -> {picked[0] if picked else 'open'}{note}"


def main(args):
    if len(args) == 2 and args[0] == "build":
        change = build
    elif len(args) == 3 and args[0] == "pick":
        change = lambda page: pick(page, args[2])
    else:
        sys.exit(__doc__)
    path = args[1]
    with open(path, encoding="utf-8", newline="") as file:
        page = file.read()
    try:
        page = change(page)
    except CanvasError as error:
        sys.exit(f"{path} is unchanged:\n{error}")
    with open(path, "w", encoding="utf-8", newline="") as file:
        file.write(page)
    print("\n".join(_summary(page)))


if __name__ == "__main__":
    main(sys.argv[1:])
