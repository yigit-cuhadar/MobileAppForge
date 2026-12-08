"""The nights of a training store.

A night is a folder `<nights><owner>/<night>/` with the segments' zip (its
members named as the night log's `sound` lines name them) and a gzipped
JSON manifest holding `log`, the forge_night_capture night log as written,
and `sounds`, each with `at` (UTC ISO 8601) and the user's `label` (null
when not given). A night without segments (a wearable's) has no clips."""

import gzip
import io
import json
import zipfile
from dataclasses import dataclass
from datetime import datetime, timedelta

# A user's label and a sound line are one when their starts are this close:
# segments start at least two seconds apart.
_SAME_SOUND = timedelta(seconds=0.5)


@dataclass(frozen=True)
class Clip:
    night: str
    file: str
    # The model's kind and confidence from the log's event line; None when
    # the morning pass never classified it.
    kind: str | None
    confidence: float | None
    # The user's answer; None when not given.
    label: str | None

    @property
    def key(self):
        return self.night + "/" + self.file


@dataclass
class Night:
    folder: str
    clips: list
    segments: bytes | None

    def audio(self, clip):
        """The clip's file bytes from the zip; None when it is not there."""
        if self.segments is None:
            return None
        with zipfile.ZipFile(io.BytesIO(self.segments)) as archive:
            try:
                return archive.read(clip.file)
            except KeyError:
                return None


def night_folders(store, config):
    """Every night folder of the store with a manifest."""
    suffix = "/" + config.manifest
    return sorted(
        name[: -len(suffix)] for name in store.list(config.nights) if name.endswith(suffix)
    )


def read_night(store, config, folder):
    manifest = json.loads(gzip.decompress(store.read(folder + "/" + config.manifest)))
    segments = store.read(folder + "/" + config.segments)
    return Night(folder, clips(folder, manifest), segments)


def clips(folder, manifest):
    lines = [_parse(line) for line in (manifest.get("log") or "").splitlines()]
    lines = [line for line in lines if line]
    start = next((line for line in lines if line.get("type") == "start"), None)
    if start is None:
        return []
    started = datetime.fromisoformat(start["startedAt"])
    events = {_key(line["at"]): line for line in lines if line.get("type") == "event"}
    labelled = [
        (datetime.fromisoformat(sound["at"]), sound["label"])
        for sound in manifest.get("sounds") or []
        if sound.get("label")
    ]
    found = []
    for line in lines:
        if line.get("type") != "sound":
            continue
        event = events.get(_key(line["at"]), {})
        at = started + timedelta(seconds=line["at"])
        label = next((lab for when, lab in labelled if abs(when - at) <= _SAME_SOUND), None)
        found.append(Clip(folder, line["file"], event.get("kind"), event.get("confidence"), label))
    return found


def _key(at):
    return round(float(at), 1)


def _parse(line):
    try:
        value = json.loads(line)
    except ValueError:
        # A last line a kill cut short.
        return None
    return value if isinstance(value, dict) else None
