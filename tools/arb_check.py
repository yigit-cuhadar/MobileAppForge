#!/usr/bin/env python3
"""Checks an app's translations against its template, `app_en.arb`.

  tools/arb_check.py <l10n dir>

Fails when an `app_<code>.arb` lacks a message the template has, has one it
does not, or uses other placeholders in a message. A regional file
(`app_zh_TW.arb`) overrides its language's file, so it may lack messages; a
script's file (`app_zh_Hans.arb`) is a language of its own and may not, since
a message it lacks shows its language's file's script. Fails too when a French
or Portuguese plural has `=1{...}` but no `one{...}`: their `one` covers 0
as well as 1, so without it a count of 0 takes `other` ("0 jours").
"""

import json
import sys
from pathlib import Path

TEMPLATE = "app_en.arb"
# Languages whose CLDR `one` also covers 0.
ONE_COVERS_ZERO = ("fr", "pt")


class Message:
    """The arguments of an ICU message and the cases of its plurals."""

    def __init__(self, text):
        self.text = text
        self.arguments = set()
        self.plurals = []  # (argument, [case selectors])
        self.pos = 0
        self._message(top=True)

    def _message(self, top=False):
        while self.pos < len(self.text):
            c = self.text[self.pos]
            if c == "{":
                self.pos += 1
                self._argument()
            elif c == "}":
                if top:
                    raise ValueError("unbalanced '}'")
                return
            else:
                self.pos += 1
        if not top:
            raise ValueError("unclosed '{'")

    def _read_until(self, stops):
        start = self.pos
        while self.pos < len(self.text) and self.text[self.pos] not in stops:
            self.pos += 1
        if self.pos == len(self.text):
            raise ValueError("unclosed '{'")
        return self.text[start : self.pos].strip()

    def _argument(self):
        name = self._read_until(",}")
        self.arguments.add(name)
        if self.text[self.pos] == "}":
            self.pos += 1
            return
        self.pos += 1
        kind = self._read_until(",}")
        if kind not in ("plural", "select", "selectordinal"):
            # number, date and time styles hold no sub-messages.
            self._read_until("}")
            self.pos += 1
            return
        self.pos += 1
        cases = []
        while True:
            selector = self._read_until("{}")
            if self.text[self.pos] == "}":
                if selector:
                    raise ValueError(f"case '{selector}' has no message")
                self.pos += 1
                break
            cases.append(selector)
            self.pos += 1
            self._message()
            self.pos += 1
        if kind == "plural":
            self.plurals.append((name, cases))


def load(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {k: v for k, v in data.items() if not k.startswith("@")}


def parse(path, key, text, errors):
    try:
        return Message(text)
    except ValueError as error:
        errors.append(f"{path.name}: {key}: {error}")
        return None


def main(argv):
    if len(argv) != 2:
        sys.exit(__doc__)
    directory = Path(argv[1])
    template_path = directory / TEMPLATE
    template = load(template_path)
    errors = []
    expected = {}
    for key, text in template.items():
        message = parse(template_path, key, text, errors)
        if message:
            expected[key] = message.arguments
    for path in sorted(directory.glob("app_*.arb")):
        if path.name == TEMPLATE:
            continue
        language, *subtags = path.stem[len("app_") :].split("_")
        messages = load(path)
        # A script (Hans) has four letters, a region (TW, 419) two or three.
        if not any(len(subtag) < 4 for subtag in subtags):
            for key in sorted(template.keys() - messages.keys()):
                errors.append(f"{path.name}: missing {key}")
        for key in sorted(messages.keys() - template.keys()):
            errors.append(f"{path.name}: {key} is not in {TEMPLATE}")
        for key in sorted(messages.keys() & template.keys()):
            message = parse(path, key, messages[key], errors)
            if not message:
                continue
            if key in expected and message.arguments != expected[key]:
                errors.append(
                    f"{path.name}: {key} uses {sorted(message.arguments)}, "
                    f"{TEMPLATE} {sorted(expected[key])}"
                )
            if language in ONE_COVERS_ZERO:
                for argument, cases in message.plurals:
                    if "=1" in cases and "one" not in cases:
                        errors.append(
                            f"{path.name}: {key}: plural of {argument} has "
                            "=1 but no one, so 0 takes other"
                        )
    for error in errors:
        print(error)
    if errors:
        sys.exit(1)
    print(f"{directory}: translations match {TEMPLATE}")


if __name__ == "__main__":
    main(sys.argv)
