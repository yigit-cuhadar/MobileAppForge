#!/usr/bin/env python3
"""Uploads one device's App Store screenshots to the app's editable version.

  tools/asc_screenshots.py <app id> <display type> <locale> <png ...>
  e.g. tools/asc_screenshots.py 1234567890 APP_IPHONE_DUO en-US \\
         apps/<name>/store/screenshots/en/duo/*.png

The version is the iOS one App Store Connect still lets change (prepare
for submission, rejected, metadata rejected, developer rejected); without
one it stops. The screenshots replace the set of that display type in
that locale, in the order given. Display types are App Store Connect's
`screenshotDisplayType` values (APP_IPHONE_67, APP_IPHONE_DUO, APP_IPAD_PRO_3GEN_129, ...).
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

import jwt

API = "https://api.appstoreconnect.apple.com"
EDITABLE = "PREPARE_FOR_SUBMISSION,REJECTED,METADATA_REJECTED,DEVELOPER_REJECTED"


def secret(name):
    tool = os.path.join(os.path.dirname(os.path.abspath(__file__)), "secret.sh")
    return subprocess.run([tool, "get", name], capture_output=True, text=True, check=True).stdout.strip()


def token():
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
    try:
        with urllib.request.urlopen(req) as r:
            text = r.read().decode()
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path}: {e.code} {e.read().decode()}")
    return json.loads(text) if text else None


def main():
    global TOKEN
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    app, display, locale, files = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
    TOKEN = token()

    versions = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS"
                           f"&filter[appStoreState]={EDITABLE}")["data"]
    if not versions:
        sys.exit("No iOS version that can change; create the next version first.")
    version = versions[0]
    print("version", version["attributes"]["versionString"], version["attributes"]["appStoreState"])

    locs = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")["data"]
    loc = next((l for l in locs if l["attributes"]["locale"] == locale), None)
    if loc is None:
        sys.exit(f"The version has no {locale} localization.")

    sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"
                       f"?filter[screenshotDisplayType]={display}")["data"]
    if sets:
        set_id = sets[0]["id"]
        for old in call("GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots?limit=50")["data"]:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
    else:
        set_id = call("POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display},
            "relationships": {"appStoreVersionLocalization": {
                "data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}},
        }})["data"]["id"]

    ids = []
    for path in files:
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
        ids.append(shot["id"])
        print("uploaded", path)

    call("PATCH", f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots",
         {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    print(f"{display} {locale}: {len(ids)} screenshots")


if __name__ == "__main__":
    main()
