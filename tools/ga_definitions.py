#!/usr/bin/env python3
"""Registers an app's custom dimensions and metrics in a Google Analytics 4 property.

  tools/ga_definitions.py [--dry-run] <property id> <definitions json>
  e.g. tools/ga_definitions.py --dry-run 123456789 apps/<name>/analytics/definitions.json

The JSON, kept in the app's repo:

  {"dimensions": [{"name": "source", "scope": "EVENT", "display": "Workout source",
                   "description": "optional"}],
   "metrics": [{"name": "duration_min", "display": "Workout minutes",
                "unit": "MINUTES", "description": "optional"}]}

`name` is the event or user parameter, `scope` EVENT or USER, `unit` one
of STANDARD (default), CURRENCY, FEET, METERS, KILOMETERS, MILES,
MILLISECONDS, SECONDS, MINUTES, HOURS. The file is checked first and every
problem is listed. Then it creates what the property lacks (matched by
parameter name and scope), patches a changed display name or description,
reports a metric whose unit differs (a unit cannot change), and lists what
the property has and the file lacks; it archives nothing. A second run
changes nothing. --dry-run prints what would change and changes nothing.

Needs env GA_SERVICE_ACCOUNT, the email of a service account that is an
Editor of the property; the Firebase CLI's own token lacks the Analytics
scope, so the script takes the CLI's token (tools/google_token.sh) and
exchanges it for a short-lived one of that service account. The CLI's
account needs the Service Account Token Creator role on it.
"""

import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request

ADMIN = "https://analyticsadmin.googleapis.com/v1beta"
IAM = "https://iamcredentials.googleapis.com/v1/projects/-/serviceAccounts/"
SCOPE = "https://www.googleapis.com/auth/analytics.edit"
UNITS = {"STANDARD", "CURRENCY", "FEET", "METERS", "KILOMETERS", "MILES",
         "MILLISECONDS", "SECONDS", "MINUTES", "HOURS"}
NAME = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")
DISPLAY = re.compile(r"^[A-Za-z][A-Za-z0-9_ ]*$")
MAX_NAME = {"EVENT": 40, "USER": 24}
MAX_COUNT = {"EVENT": 50, "USER": 25, "metrics": 50}
KEYS = {"dimensions": ({"name", "scope", "display"}, {"description"}),
        "metrics": ({"name", "display"}, {"unit", "description"})}

TOKEN = None


def call(method, url, body=None):
    req = urllib.request.Request(
        url, data=json.dumps(body).encode() if body is not None else None, method=method,
        headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            text = r.read().decode()
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            raw = json.loads(raw)["error"]["message"]
        except (ValueError, KeyError, TypeError):
            pass
        note = ""
        if e.code == 403 and url.startswith(ADMIN):
            note = "\nThe service account must be an Editor of the property."
        sys.exit(f"{method} {url.split('?')[0]}: {e.code} {raw}{note}")
    return json.loads(text) if text else {}


def validate(spec):
    """Returns the list of problems with the parsed definitions file."""
    if not isinstance(spec, dict):
        return ["The file must hold a JSON object."]
    bad = [f"Unknown top-level key {k!r}." for k in sorted(set(spec) - set(KEYS))]
    seen_display, seen_name, counts = {}, set(), {}
    for kind in KEYS:
        items = spec.get(kind, [])
        if not isinstance(items, list):
            bad.append(f"{kind} must be a list.")
            continue
        required, optional = KEYS[kind]
        for i, d in enumerate(items):
            where = f"{kind}[{i}]"
            if not isinstance(d, dict):
                bad.append(f"{where} must be an object.")
                continue
            bad += [f"{where}: unknown key {k!r}." for k in sorted(set(d) - required - optional)]
            bad += [f"{where}: missing {k!r}." for k in sorted(required - set(d))]
            if not all(isinstance(d.get(k, ""), str) for k in required | optional):
                bad.append(f"{where}: every value must be a string.")
                continue
            scope = d.get("scope", "EVENT") if kind == "metrics" else d.get("scope")
            name, display = d.get("name", ""), d.get("display", "")
            where = f"{where} ({name})"
            if kind == "dimensions" and scope not in MAX_NAME:
                bad.append(f"{where}: scope must be EVENT or USER.")
                continue
            limit = MAX_NAME.get(scope, 40)
            if "name" in d and not (NAME.match(name) and len(name) <= limit):
                bad.append(f"{where}: name must match {NAME.pattern} and be at most {limit} characters.")
            if "display" in d:
                if not (DISPLAY.match(display) and len(display) <= 82):
                    bad.append(f"{where}: display must start with a letter, hold only letters, digits, "
                               "spaces and underscores, and be at most 82 characters.")
                if display in seen_display:
                    bad.append(f"{where}: display {display!r} is also used by {seen_display[display]}.")
                seen_display.setdefault(display, where)
            if len(d.get("description", "")) > 150:
                bad.append(f"{where}: description is over 150 characters.")
            if kind == "metrics" and d.get("unit", "STANDARD") not in UNITS:
                bad.append(f"{where}: unit must be one of {sorted(UNITS)}.")
            if "name" in d and (kind, name, scope) in seen_name:
                bad.append(f"{where}: name {name!r} is listed twice for {scope}.")
            seen_name.add((kind, name, scope))
            key = scope if kind == "dimensions" else kind
            counts[key] = counts.get(key, 0) + 1
    bad += [f"At most {MAX_COUNT[k]} {k if k == 'metrics' else k + ' dimensions'} are allowed, found {n}."
            for k, n in counts.items() if n > MAX_COUNT[k]]
    return bad


def list_all(path):
    out, page = [], ""
    while True:
        r = call("GET", f"{ADMIN}/{path}?pageSize=200{page}")
        out += r.get(path.rsplit("/", 1)[1], [])
        if not r.get("nextPageToken"):
            return out
        page = "&pageToken=" + r["nextPageToken"]


def sync(prop, kind, wanted, dry):
    """Creates and patches one kind of definition; `wanted` items carry
    parameterName, scope, displayName, optional description, measurementUnit."""
    path = f"properties/{prop}/" + ("customDimensions" if kind == "dimensions" else "customMetrics")
    have = {(r["parameterName"], r["scope"]): r for r in list_all(path)}
    label = kind[:-1]
    for w in wanted:
        key = (w["parameterName"], w["scope"])
        name = f"{w['parameterName']} ({w['scope']})"
        r = have.pop(key, None)
        if r is None:
            print(f"  create {label} {name}: {w['displayName']}")
            if not dry:
                call("POST", f"{ADMIN}/{path}", w)
            continue
        if kind == "metrics" and r.get("measurementUnit") != w["measurementUnit"]:
            print(f"  {label} {name}: unit is {r.get('measurementUnit')}, file says "
                  f"{w['measurementUnit']}; a unit cannot change")
        patch = {k: w[k] for k in ("displayName", "description") if k in w and r.get(k, "") != w[k]}
        if patch:
            print(f"  patch {label} {name}: " + ", ".join(f"{k} {r.get(k, '')!r} -> {v!r}" for k, v in patch.items()))
            if not dry:
                call("PATCH", f"{ADMIN}/{r['name']}?updateMask=" + ",".join(patch), patch)
    for (param, scope), r in sorted(have.items()):
        print(f"  not in file: {label} {param} ({scope}): {r['displayName']}")


def token():
    account = os.environ.get("GA_SERVICE_ACCOUNT")
    if not account:
        sys.exit("Set GA_SERVICE_ACCOUNT to the email of a service account that is an Editor of the "
                 "GA4 property.")
    here = os.path.dirname(os.path.abspath(__file__))
    owner = subprocess.run([os.path.join(here, "google_token.sh")], capture_output=True, text=True)
    if owner.returncode:
        sys.exit(owner.stderr.strip() or "tools/google_token.sh failed.")
    global TOKEN
    TOKEN = owner.stdout
    TOKEN = call("POST", f"{IAM}{account}:generateAccessToken",
                 {"scope": [SCOPE], "lifetime": "900s"})["accessToken"]


def main():
    args = sys.argv[1:]
    dry = "--dry-run" in args
    args = [a for a in args if a != "--dry-run"]
    if len(args) != 2:
        sys.exit(__doc__)
    prop = args[0]
    if not prop.isdigit():
        sys.exit("The property id is the number from GA4 Admin > Property details.")
    try:
        spec = json.load(open(args[1], encoding="utf-8"))
    except (OSError, ValueError) as e:
        sys.exit(f"{args[1]}: {e}")
    problems = validate(spec)
    if problems:
        sys.exit("\n".join(problems))

    def wanted(d, scope, extra):
        w = {"parameterName": d["name"], "displayName": d["display"], "scope": scope, **extra}
        if "description" in d:
            w["description"] = d["description"]
        return w

    token()
    print("property", prop, "(dry run)" if dry else "")
    sync(prop, "dimensions", [wanted(d, d["scope"], {}) for d in spec.get("dimensions", [])], dry)
    sync(prop, "metrics", [wanted(d, "EVENT", {"measurementUnit": d.get("unit", "STANDARD")})
                           for d in spec.get("metrics", [])], dry)


if __name__ == "__main__":
    main()
