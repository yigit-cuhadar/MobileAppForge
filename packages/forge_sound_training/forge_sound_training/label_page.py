"""The gold set's labelling page, served on this machine only: it plays
each clip of the gold set's nights in turn and takes one label per clip,
written to the store's gold set at every answer."""

import hmac
import json
import os
import secrets
import urllib.parse
from http.server import BaseHTTPRequestHandler, HTTPServer

from .config import TrainingError
from .gold import GoldSet
from .nights import read_night

_PAGE = os.path.join(os.path.dirname(__file__), "label_page.html")
_TYPES = {".m4a": "audio/mp4", ".wav": "audio/wav"}


class Labelling:
    """The gold set's clips and their labels, saved through [store]."""

    def __init__(self, store, config):
        self.store, self.config = store, config
        self.gold = GoldSet.load(store, config)
        nights = (read_night(store, config, folder) for folder in self.gold.nights)
        self.nights = [night for night in nights if night is not None]
        self.clips = [(night, clip) for night in self.nights for clip in night.clips]

    def listing(self):
        return {
            "labels": list(self.config.labels),
            "other": self.config.other,
            "clips": [
                {
                    "night": self.nights.index(night) + 1,
                    "day": night.folder.rsplit("/", 1)[-1],
                    "label": self.gold.labels.get(clip.key),
                    "audio": night.segments is not None,
                }
                for night, clip in self.clips
            ],
        }

    def audio(self, i):
        """The clip's bytes and type; None bytes when it has none or they
        cannot be read."""
        night, clip = self.clips[i]
        try:
            data = night.audio(clip)
        except Exception:
            data = None
        return data, _TYPES.get(os.path.splitext(clip.file)[1], "application/octet-stream")

    def label(self, i, label):
        night, clip = self.clips[i]
        self.gold.label(clip.key, label, self.config)
        self.gold.save(self.store, self.config)


def server(labelling, port):
    """The page's server on 127.0.0.1 and the URL to open, which carries
    the session's token. Every request must name this server as its Host
    (no other site's name resolving here) and every API call must carry
    the token, a label a JSON body: another site open in the browser can
    then neither read the clips nor write labels."""
    token = secrets.token_urlsafe(24)
    hosts = set()

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            path, allowed = self._check()
            if not allowed:
                return
            if path == "/":
                with open(_PAGE, "rb") as f:
                    self._send(200, f.read(), "text/html; charset=utf-8")
            elif path == "/api/clips":
                self._json(labelling.listing())
            elif path.startswith("/api/audio/"):
                i = self._index(path)
                data, kind = labelling.audio(i) if i is not None else (None, None)
                if data is None:
                    self._send(404, b"", "text/plain")
                else:
                    self._send(200, data, kind)
            else:
                self._send(404, b"", "text/plain")

        def do_POST(self):
            path, allowed = self._check()
            if not allowed:
                return
            if not path.startswith("/api/label/"):
                return self._send(404, b"", "text/plain")
            kind = (self.headers.get("Content-Type") or "").split(";")[0].strip().lower()
            if kind != "application/json":
                return self._send(415, b"", "text/plain")
            i = self._index(path)
            try:
                body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)))
                if i is None or not isinstance(body, dict):
                    raise ValueError
                labelling.label(i, body.get("label"))
            except (ValueError, TrainingError):
                return self._send(400, b"", "text/plain")
            self._json({"saved": True})

        def _check(self):
            """The request's path, and whether it may be served (a refusal
            is sent here)."""
            url = urllib.parse.urlsplit(self.path)
            if self.headers.get("Host") not in hosts:
                self._send(403, b"", "text/plain")
                return url.path, False
            if url.path.startswith("/api/"):
                given = urllib.parse.parse_qs(url.query).get("token", [""])[0]
                if not hmac.compare_digest(given.encode(), token.encode()):
                    self._send(403, b"", "text/plain")
                    return url.path, False
            return url.path, True

        def _index(self, path):
            tail = path.rsplit("/", 1)[1]
            if not tail.isdigit() or int(tail) >= len(labelling.clips):
                return None
            return int(tail)

        def _json(self, value):
            self._send(200, json.dumps(value).encode(), "application/json")

        def _send(self, status, body, kind):
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    httpd = HTTPServer(("127.0.0.1", port), Handler)
    bound = httpd.server_address[1]
    hosts.update({f"127.0.0.1:{bound}", f"localhost:{bound}"})
    return httpd, f"http://127.0.0.1:{bound}/?token={token}"


def serve(labelling, port):
    httpd, url = server(labelling, port)
    print(f"Labelling page: {url} (Ctrl-C to stop)")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
