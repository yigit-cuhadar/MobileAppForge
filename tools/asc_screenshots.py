#!/usr/bin/env python3
"""Uploads one device's App Store screenshots to the app's editable version
or to one of its custom product pages.

  tools/asc_screenshots.py [--dry-run] [--page <name>] <app id> <display type> <locale> <png ...>
  e.g. tools/asc_screenshots.py 1234567890 APP_IPHONE_DUO en-US \\
         apps/<name>/store/screenshots/en/duo/*.png
       tools/asc_screenshots.py --dry-run --page "Smart alarm" 1234567890 \\
         APP_IPHONE_67 de-DE apps/<name>/store/screenshots/de/alarm/*.png

Without --page the target is the iOS version App Store Connect still lets
change (prepare for submission, rejected, metadata rejected, developer
rejected); without one it stops. With --page it is the custom product page
of that name (its reference name), in its version that can still change
(prepare for submission, rejected). Either way the locale must already
exist there. The screenshots replace the set of that display type in that
locale, in the order given. --dry-run prints what would change and changes
nothing. Display types are App Store Connect's `screenshotDisplayType`
values (APP_IPHONE_67, APP_IPHONE_DUO, APP_IPAD_PRO_3GEN_129, ...).
Needs PyJWT and the keychain secrets ASC_API_KEY_P8 (base64 of the .p8),
ASC_KEY_ID and ASC_ISSUER_ID.
"""

import base64
import hashlib
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from urllib.parse import quote

API = "https://api.appstoreconnect.apple.com"
EDITABLE = "PREPARE_FOR_SUBMISSION,REJECTED,METADATA_REJECTED,DEVELOPER_REJECTED"
PAGE_EDITABLE = {"PREPARE_FOR_SUBMISSION", "REJECTED"}


def secret(name):
    tool = os.path.join(os.path.dirname(os.path.abspath(__file__)), "secret.sh")
    return subprocess.run([tool, "get", name], capture_output=True, text=True, check=True).stdout.strip()


def token():
    import jwt

    key = base64.b64decode(secret("ASC_API_KEY_P8")).decode()
    now = int(time.time())
    return jwt.encode(
        {"iss": secret("ASC_ISSUER_ID"), "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        key,
        algorithm="ES256",
        headers={"kid": secret("ASC_KEY_ID"), "typ": "JWT"},
    )


TOKEN = None


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        url, data=data, method=method,
        headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"},
    )
    # A dropped connection is retried for reads only: a write may have landed.
    for attempt in range(3 if method == "GET" else 1):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                text = r.read().decode()
            break
        except urllib.error.HTTPError as e:
            sys.exit(f"{method} {path}: {e.code} {e.read().decode()}")
        except (urllib.error.URLError, TimeoutError) as e:
            if attempt == 2 or method != "GET":
                sys.exit(f"{method} {path}: {e}")
            time.sleep(5)
    return json.loads(text) if text else None


def parse(argv):
    """(dry run, page name or None, app, display type, locale, files)."""
    args = list(argv)
    dry, page = False, None
    while args and args[0].startswith("--"):
        flag = args.pop(0)
        if flag == "--dry-run":
            dry = True
        elif flag == "--page" and args:
            page = args.pop(0)
        else:
            sys.exit(__doc__)
    if len(args) < 4:
        sys.exit(__doc__)
    return dry, page, args[0], args[1], args[2], args[3:]


def version_localization(call, app, locale):
    """The editable version's localization: (kind, id, label)."""
    versions = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS"
                           f"&filter[appStoreState]={EDITABLE}")["data"]
    if not versions:
        sys.exit("No iOS version that can change; create the next version first.")
    version = versions[0]
    label = f"version {version['attributes']['versionString']} {version['attributes']['appStoreState']}"
    locs = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")["data"]
    loc = next((l for l in locs if l["attributes"]["locale"] == locale), None)
    if loc is None:
        sys.exit(f"The version has no {locale} localization.")
    return "appStoreVersionLocalizations", loc["id"], label


def page_localization(call, app, name, locale):
    """The custom product page's editable localization: (kind, id, label)."""
    pages = call("GET", f"/v1/apps/{app}/appCustomProductPages?limit=50")["data"]
    page = next((p for p in pages if p["attributes"]["name"] == name), None)
    if page is None:
        names = ", ".join(p["attributes"]["name"] for p in pages) or "none"
        sys.exit(f"No custom product page named {name!r} (pages: {names}).")
    versions = call("GET", f"/v1/appCustomProductPages/{page['id']}/appCustomProductPageVersions")["data"]
    version = next((v for v in versions if v["attributes"]["state"] in PAGE_EDITABLE), None)
    if version is None:
        sys.exit(f"Page {name!r} has no version that can change.")
    label = f"page {name!r} version {version['attributes']['version']} {version['attributes']['state']}"
    locs = call("GET", f"/v1/appCustomProductPageVersions/{version['id']}"
                       "/appCustomProductPageLocalizations?limit=50")["data"]
    loc = next((l for l in locs if l["attributes"]["locale"] == locale), None)
    if loc is None:
        sys.exit(f"Page {name!r} has no {locale} localization.")
    return "appCustomProductPageLocalizations", loc["id"], label


def existing_set(call, kind, loc_id, display):
    """The set of that display type and its screenshots' ids, or (None, [])."""
    sets = call("GET", f"/v1/{kind}/{loc_id}/appScreenshotSets"
                       f"?filter[screenshotDisplayType]={quote(display)}")["data"]
    if not sets:
        return None, []
    shots = call("GET", f"/v1/appScreenshotSets/{sets[0]['id']}/appScreenshots?limit=50")["data"]
    return sets[0]["id"], [s["id"] for s in shots]


def upload(call, set_id, path):
    blob = open(path, "rb").read()
    shot = call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": os.path.basename(path), "fileSize": len(blob)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}},
    }})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        part = blob[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op["method"],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    call("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()},
    }})
    return shot["id"]


def run(call, argv, out=print):
    dry, page, app, display, locale, files = parse(argv)
    missing = [f for f in files if not os.path.isfile(f)]
    if missing:
        sys.exit("No such file: " + ", ".join(missing))
    if page is None:
        kind, loc_id, label = version_localization(call, app, locale)
    else:
        kind, loc_id, label = page_localization(call, app, page, locale)
    out(label)
    set_id, old = existing_set(call, kind, loc_id, display)
    if dry:
        action = f"replace the {len(old)} screenshots of" if set_id else "create"
        out(f"would {action} the {display} {locale} set with {len(files)}: "
            + ", ".join(os.path.basename(f) for f in files))
        return
    if set_id:
        for shot in old:
            call("DELETE", f"/v1/appScreenshots/{shot}")
    else:
        set_id = call("POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display},
            "relationships": {kind[:-1]: {"data": {"type": kind, "id": loc_id}}},
        }})["data"]["id"]
    ids = []
    for path in files:
        ids.append(upload(call, set_id, path))
        out("uploaded " + path)
    call("PATCH", f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
         {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    out(f"{display} {locale}: {len(ids)} screenshots")


def main():
    global TOKEN
    parse(sys.argv[1:])
    TOKEN = token()
    run(call, sys.argv[1:])


if __name__ == "__main__":
    main()
