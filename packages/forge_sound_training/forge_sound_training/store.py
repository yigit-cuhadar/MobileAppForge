"""Where the nights are: a Cloud Storage bucket, or a local folder laid out
the same way (for tests and runs on this machine)."""

import json
import os
import urllib.parse
import urllib.request

from .config import TrainingError

_API = "https://storage.googleapis.com/storage/v1/b/"
_UPLOAD = "https://storage.googleapis.com/upload/storage/v1/b/"


class LocalStore:
    def __init__(self, root):
        self.root = root

    def list(self, prefix):
        found = []
        for folder, _, files in os.walk(self.root):
            for name in files:
                path = os.path.relpath(os.path.join(folder, name), self.root)
                path = path.replace(os.sep, "/")
                if path.startswith(prefix):
                    found.append(path)
        return sorted(found)

    def read(self, name):
        """The object's bytes; None when there is none."""
        path = os.path.join(self.root, name)
        if not os.path.isfile(path):
            return None
        with open(path, "rb") as f:
            return f.read()

    def write(self, name, data, content_type):
        path = os.path.join(self.root, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)


class BucketStore:
    """A bucket through the Cloud Storage JSON API, with an OAuth access
    token. Errors name no object: object names hold user ids."""

    def __init__(self, bucket, token):
        self.bucket = bucket
        self._token = token

    def list(self, prefix):
        names, page = [], None
        while True:
            query = {"prefix": prefix, "fields": "items(name),nextPageToken"}
            if page:
                query["pageToken"] = page
            body = json.loads(
                self._call(_API + self.bucket + "/o?" + urllib.parse.urlencode(query))
            )
            names += [item["name"] for item in body.get("items", [])]
            page = body.get("nextPageToken")
            if not page:
                return sorted(names)

    def read(self, name):
        url = _API + self.bucket + "/o/" + urllib.parse.quote(name, safe="") + "?alt=media"
        return self._call(url, missing_ok=True)

    def write(self, name, data, content_type):
        query = urllib.parse.urlencode({"uploadType": "media", "name": name})
        self._call(
            _UPLOAD + self.bucket + "/o?" + query, data=data, headers={"Content-Type": content_type}
        )

    def _call(self, url, data=None, headers=None, missing_ok=False):
        request = urllib.request.Request(url, data=data, headers=headers or {})
        request.add_header("Authorization", "Bearer " + self._token)
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if missing_ok and error.code == 404:
                return None
            raise TrainingError(f"Cloud Storage answered {error.code}") from None


def copy(source, target, config):
    """Copies what a run reads from [source] to [target]: every night, the
    gold set and the live release with its model."""
    names = source.list(config.nights)
    release = source.read(config.live)
    if release is not None:
        names.append(json.loads(release)["object"])
    for name in names + [config.gold, config.live]:
        data = source.read(name)
        if data is not None:
            target.write(name, data, "application/octet-stream")


def open_store(location, token=None):
    """`gs://<bucket>` with [token], or a local folder."""
    if location.startswith("gs://"):
        if not token:
            raise TrainingError("A bucket needs GOOGLE_ACCESS_TOKEN")
        return BucketStore(location[len("gs://") :].strip("/"), token)
    return LocalStore(location)
