#!/usr/bin/env python3
"""Enters an app's App Store listing texts into App Store Connect.

  tools/asc_listing.py [--dry-run] <app id> <store dir> [locale ...]
  e.g. tools/asc_listing.py --dry-run 1234567890 apps/<name>/store de en-GB

Reads `<store dir>/app_store_<locale>.txt` (every one, or the locales
named) and sets, per locale, the app info's name, subtitle and privacy
policy URL, and the editable iOS version's description, keywords,
promotional text, support and marketing URLs and, once the app has a
version on sale, What's New. A localization that does not exist yet is
created. --dry-run prints what would change and changes nothing.

A file holds sections: a line that is only a known header (NAME,
SUBTITLE, KEYWORDS, PROMOTIONAL TEXT, WHAT'S NEW, DESCRIPTION, SUPPORT
URL, MARKETING URL, PRIVACY POLICY URL, ...), then its text up to the
next known header. Text before the first header is a note and is not
entered. A file's locale is its App Store Connect locale or a short form
of it (`en` is en-US, `de` de-DE, `pt` pt-BR, `nb` no; see LOCALES).
Needs PyJWT and the keychain secrets ASC_API_KEY_P8 (base64 of the .p8),
ASC_KEY_ID and ASC_ISSUER_ID.
"""

import base64
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
EDITABLE = "PREPARE_FOR_SUBMISSION,REJECTED,METADATA_REJECTED,DEVELOPER_REJECTED"
ON_SALE = "READY_FOR_SALE,REPLACED_WITH_NEW_VERSION,DEVELOPER_REMOVED_FROM_SALE,REMOVED_FROM_SALE"

# File locale -> App Store Connect locale, where they differ.
LOCALES = {
    "ar": "ar-SA", "de": "de-DE", "en": "en-US", "es": "es-ES", "fr": "fr-FR",
    "nl": "nl-NL", "pt": "pt-BR", "nb": "no",
}

HEADERS = [
    "NAME", "SUBTITLE", "KEYWORDS", "PROMOTIONAL TEXT", "SUBSCRIPTION DESCRIPTION",
    "WHAT'S NEW", "DESCRIPTION", "SUPPORT URL", "MARKETING URL", "PRIVACY POLICY URL",
    "LICENSE AGREEMENT", "NOTES",
]
LIMITS = {"NAME": 30, "SUBTITLE": 30, "KEYWORDS": 100, "PROMOTIONAL TEXT": 170,
          "DESCRIPTION": 4000, "WHAT'S NEW": 4000}

# Section -> (resource, attribute).
INFO = {"NAME": "name", "SUBTITLE": "subtitle", "PRIVACY POLICY URL": "privacyPolicyUrl"}
VERSION = {"DESCRIPTION": "description", "KEYWORDS": "keywords",
           "PROMOTIONAL TEXT": "promotionalText", "SUPPORT URL": "supportUrl",
           "MARKETING URL": "marketingUrl", "WHAT'S NEW": "whatsNew"}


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
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        API + path, data=data, method=method,
        headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req) as r:
            text = r.read().decode()
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path}: {e.code} {e.read().decode()}")
    return json.loads(text) if text else None


def sections(path):
    found, current = {}, None
    for line in open(path, encoding="utf-8").read().splitlines():
        if line.strip() in HEADERS:
            current = line.strip()
            found[current] = []
        elif current:
            found[current].append(line)
    out = {k: "\n".join(v).strip() for k, v in found.items()}
    # A URL section may carry a note on the lines after the URL.
    for k in ("SUPPORT URL", "MARKETING URL", "PRIVACY POLICY URL"):
        if k in out:
            url = out[k].split()[0] if out[k] else ""
            if url.startswith("https://"):
                out[k] = url
            else:
                del out[k]
    for k, limit in LIMITS.items():
        if k in out and len(out[k]) > limit:
            sys.exit(f"{path}: {k} is {len(out[k])} characters, over {limit}")
    if "KEYWORDS" in out and re.search(r",\s", out["KEYWORDS"]):
        sys.exit(f"{path}: KEYWORDS has a space after a comma")
    return out


def upsert(kind, parent_kind, parent_id, existing, locale, attrs, dry):
    current = existing.get(locale)
    if current is None:
        print(f"  {kind} {locale}: create {sorted(attrs)}")
        if not dry:
            call("POST", f"/v1/{kind}", {"data": {
                "type": kind, "attributes": {"locale": locale, **attrs},
                "relationships": {parent_kind: {"data": {"type": parent_kind + "s", "id": parent_id}}},
            }})
        return
    changed = {k: v for k, v in attrs.items() if current["attributes"].get(k) != v}
    if not changed:
        print(f"  {kind} {locale}: unchanged")
        return
    print(f"  {kind} {locale}: set {sorted(changed)}")
    if not dry:
        call("PATCH", f"/v1/{kind}/{current['id']}", {"data": {
            "type": kind, "id": current["id"], "attributes": changed}})


def main():
    global TOKEN
    args = sys.argv[1:]
    dry = "--dry-run" in args
    args = [a for a in args if a != "--dry-run"]
    if len(args) < 2:
        sys.exit(__doc__)
    app, store, wanted = args[0], args[1], args[2:]
    files = sorted(f for f in os.listdir(store) if re.fullmatch(r"app_store_[A-Za-z-]+\.txt", f)
                   and f[len("app_store_"):-4] not in ("declarations", "retention_message"))
    if wanted:
        files = [f for f in files if f[len("app_store_"):-4] in wanted]
        if len(files) != len(wanted):
            sys.exit(f"Not every locale named has a file in {store}")
    TOKEN = token()

    versions = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS"
                           f"&filter[appStoreState]={EDITABLE}")["data"]
    if not versions:
        sys.exit("No iOS version that can change; create the next version first.")
    version = versions[0]
    on_sale = call("GET", f"/v1/apps/{app}/appStoreVersions?filter[platform]=IOS"
                          f"&filter[appStoreState]={ON_SALE}&limit=1")["data"]
    infos = [i for i in call("GET", f"/v1/apps/{app}/appInfos")["data"]
             if i["attributes"]["appStoreState"] in EDITABLE.split(",")]
    if not infos:
        sys.exit("No app info that can change.")
    info = infos[0]
    print("version", version["attributes"]["versionString"], version["attributes"]["appStoreState"],
          "(dry run)" if dry else "")

    info_locs = {l["attributes"]["locale"]: l for l in
                 call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50")["data"]}
    version_locs = {l["attributes"]["locale"]: l for l in
                    call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")["data"]}

    for f in files:
        short = f[len("app_store_"):-4]
        locale = LOCALES.get(short, short)
        text = sections(os.path.join(store, f))
        print(f"{short} -> {locale}")
        info_attrs = {a: text[k] for k, a in INFO.items() if text.get(k)}
        version_attrs = {a: text[k] for k, a in VERSION.items() if text.get(k)}
        if not on_sale:
            version_attrs.pop("whatsNew", None)
        if info_attrs:
            upsert("appInfoLocalizations", "appInfo", info["id"], info_locs, locale, info_attrs, dry)
        if version_attrs:
            # Creating the app info's localization creates the version's too.
            if not dry and locale not in version_locs:
                version_locs = {l["attributes"]["locale"]: l for l in call(
                    "GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")["data"]}
            upsert("appStoreVersionLocalizations", "appStoreVersion", version["id"],
                   version_locs, locale, version_attrs, dry)


if __name__ == "__main__":
    main()
