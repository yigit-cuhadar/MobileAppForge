"""Exits 0 when flutter build arguments give a non-empty value for a define.

    python3 -I tools/dart_define_set.py <NAME> [flutter build args...]

Reads `--dart-define NAME=v` and `--dart-define=NAME=v`, and the files of
`--dart-define-from-file` (JSON, or `NAME=value` lines), relative to the
current directory as flutter reads them. Used by tools/ios_upload.sh and
tools/android_upload.sh.
"""

import json
import sys


def from_file(path, name):
    try:
        text = open(path, encoding="utf-8").read()
    except OSError:
        return ""
    if path.endswith(".json"):
        try:
            value = json.loads(text).get(name, "")
        except (ValueError, AttributeError):
            return ""
        return str(value) if value is not None else ""
    for line in text.splitlines():
        key, sep, value = line.partition("=")
        if sep and key.strip() == name:
            return value.strip().strip("\"'")
    return ""


def main():
    name, args = sys.argv[1], sys.argv[2:]
    found = ""
    for i, arg in enumerate(args):
        flag, sep, value = arg.partition("=")
        if not sep:
            value = args[i + 1] if i + 1 < len(args) else ""
        if flag == "--dart-define":
            key, has, defined = value.partition("=")
            if has and key == name:
                found = defined
        elif flag == "--dart-define-from-file":
            found = from_file(value, name) or found
    sys.exit(0 if found else 1)


main()
