"""The gold set's labelling page, served on this machine only: it plays
each clip of the gold set's nights in turn and takes one label per clip,
written to the store's gold set at every answer."""

import json
import os
from http.server import BaseHTTPRequestHandler, HTTPServer

from .gold import GoldSet
from .nights import read_night

_PAGE = os.path.join(os.path.dirname(__file__), "label_page.html")
_TYPES = {".m4a": "audio/mp4", ".wav": "audio/wav"}


class Labelling:
    """The gold set's clips and their labels, saved through [store]."""

    def __init__(self, store, config):
        self.store, self.config = store, config
        self.gold = GoldSet.load(store, config)
        self.nights = [read_night(store, config, folder) for folder in self.gold.nights]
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
        night, clip = self.clips[i]
        data = night.audio(clip)
        return data, _TYPES.get(os.path.splitext(clip.file)[1], "application/octet-stream")

    def label(self, i, label):
        night, clip = self.clips[i]
        self.gold.label(clip.key, label, self.config)
        self.gold.save(self.store, self.config)


def serve(labelling, port):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path == "/":
                with open(_PAGE, "rb") as f:
                    self._send(200, f.read(), "text/html; charset=utf-8")
            elif self.path == "/api/clips":
                self._json(labelling.listing())
            elif self.path.startswith("/api/audio/"):
                data, kind = labelling.audio(int(self.path.rsplit("/", 1)[1]))
                if data is None:
                    self._send(404, b"", "text/plain")
                else:
                    self._send(200, data, kind)
            else:
                self._send(404, b"", "text/plain")

        def do_POST(self):
            if not self.path.startswith("/api/label/"):
                return self._send(404, b"", "text/plain")
            body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            labelling.label(int(self.path.rsplit("/", 1)[1]), body["label"])
            self._json({"saved": True})

        def _json(self, value):
            self._send(200, json.dumps(value).encode(), "application/json")

        def _send(self, status, body, kind):
            self.send_response(status)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *args):
            pass

    server = HTTPServer(("127.0.0.1", port), Handler)
    print(f"Labelling page: http://127.0.0.1:{port}/ (Ctrl-C to stop)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
