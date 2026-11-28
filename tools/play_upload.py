"""Uploads an Android App Bundle to a Google Play track in one edit.

    <service account key JSON on stdin> | python3 -I tools/play_upload.py <package> <track> <bundle.aab>

Used by tools/android_upload.sh. Needs the cryptography package.
"""

import base64
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications"


def b64(data: bytes) -> bytes:
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def access_token(account: dict) -> str:
    now = int(time.time())
    header = b64(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claims = b64(json.dumps({
        "iss": account["client_email"],
        "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": account["token_uri"],
        "iat": now,
        "exp": now + 3600,
    }).encode())
    key = serialization.load_pem_private_key(account["private_key"].encode(), None)
    signature = key.sign(header + b"." + claims, padding.PKCS1v15(), hashes.SHA256())
    assertion = (header + b"." + claims + b"." + b64(signature)).decode()
    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": assertion,
    }).encode()
    with urllib.request.urlopen(account["token_uri"], body) as response:
        return json.load(response)["access_token"]


def call(token: str, method: str, url: str, body=None, content_type="application/json"):
    data = json.dumps(body).encode() if isinstance(body, dict) else body
    request = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {token}",
        "Content-Type": content_type,
    })
    try:
        with urllib.request.urlopen(request, timeout=600) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"{method} {url}: {error.code} {error.read().decode()}") from None


def main() -> None:
    package, track, bundle = sys.argv[1:4]
    token = access_token(json.load(sys.stdin))
    app = f"{API}/{package}"
    edit = call(token, "POST", f"{app}/edits")["id"]
    with open(bundle, "rb") as file:
        uploaded = call(
            token, "POST",
            f"{UPLOAD}/{package}/edits/{edit}/bundles?uploadType=media",
            file.read(), "application/octet-stream",
        )
    code = uploaded["versionCode"]
    # An app that has never been published takes draft releases only.
    for status in ("completed", "draft"):
        try:
            call(token, "PUT", f"{app}/edits/{edit}/tracks/{track}", {
                "track": track,
                "releases": [{"versionCodes": [str(code)], "status": status}],
            })
            call(token, "POST", f"{app}/edits/{edit}:commit")
            break
        except RuntimeError as error:
            if status == "draft" or "draft app" not in str(error):
                raise
    print(f"Version code {code} is on the {track} track as a {status} release.")


if __name__ == "__main__":
    main()
