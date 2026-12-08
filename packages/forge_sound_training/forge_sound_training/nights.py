"""The nights of a training store.

A night is a folder `<nights><owner>/<night>/` with the segments' zip (its
members named as the night log's `sound` lines name them) and a gzipped
JSON manifest holding `log`, the forge_night_capture night log as written,
and `sounds`, each with `at` (UTC ISO 8601) and the user's `label` (null
when not given). A night without segments (a wearable's) has no clips.
One bad night never stops a run: a manifest that cannot be read is no
night, and a sound or a line that cannot is left out; both are counted."""

import gzip
import io
import json
import zipfile
import zlib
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
    # Noise because the phone failed to classify it (the event line's
    # `unclassified`), not because no kind reached its threshold.
    unclassified: bool = False

    @property
    def key(self):
        return self.night + "/" + self.file


@dataclass
class Night:
    folder: str
    clips: list
    segments: bytes | None
    # The manifest's sounds and the log's sound lines that could not be
    # read (no time zone, a missing field), left out.
    bad_labels: int = 0
    bad_clips: int = 0

    def audio(self, clip):
        """The clip's file bytes from the zip; None when it is not there.
        Raises when the zip cannot be read."""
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
    """The night at [folder]; None when its manifest cannot be read."""
    try:
        manifest = json.loads(gzip.decompress(store.read(folder + "/" + config.manifest)))
    except (OSError, EOFError, ValueError, TypeError, zlib.error):
        return None
    return parse_night(folder, manifest, store.read(folder + "/" + config.segments))


def parse_night(folder, manifest, segments):
    """The night of a decoded [manifest]; None when it lacks what a night
    needs (its log, a start time with a time zone)."""
    if not isinstance(manifest, dict):
        return None
    log, sounds = manifest.get("log"), manifest.get("sounds")
    if not isinstance(log, str | None) or not isinstance(sounds, list | None):
        return None
    lines = [line for line in map(_parse, (log or "").splitlines()) if line]
    start = next((line for line in lines if line.get("type") == "start"), None)
    if start is None:
        return Night(folder, [], segments)
    started = _time(start.get("startedAt"))
    if started is None:
        return None
    events = {}
    for line in lines:
        at = _seconds(line.get("at"))
        if line.get("type") == "event" and at is not None:
            events[_key(at)] = line
    labelled, bad_labels = [], 0
    for sound in sounds or []:
        when = _time(sound.get("at")) if isinstance(sound, dict) else None
        label = sound.get("label") if isinstance(sound, dict) else None
        if when is None or "label" not in sound or not isinstance(label, str | None):
            bad_labels += 1
        elif label:
            labelled.append((when, label))
    found, bad_clips = [], 0
    for line in lines:
        if line.get("type") != "sound":
            continue
        seconds, file = _seconds(line.get("at")), line.get("file")
        if seconds is None or not isinstance(file, str) or not file:
            bad_clips += 1
            continue
        event = events.get(_key(seconds), {})
        kind, confidence = event.get("kind"), event.get("confidence")
        if not isinstance(kind, str):
            kind = None
        if not isinstance(confidence, int | float) or isinstance(confidence, bool):
            confidence = None
        at = started + timedelta(seconds=seconds)
        label = next((lab for when, lab in labelled if abs(when - at) <= _SAME_SOUND), None)
        unclassified = event.get("unclassified") is True
        found.append(Clip(folder, file, kind, confidence, label, unclassified))
    return Night(folder, found, segments, bad_labels, bad_clips)


def _time(value):
    """An ISO 8601 time with its zone; None for anything else."""
    if not isinstance(value, str):
        return None
    try:
        time = datetime.fromisoformat(value)
    except ValueError:
        return None
    return time if time.tzinfo is not None else None


def _seconds(value):
    if isinstance(value, bool) or not isinstance(value, int | float):
        return None
    return float(value)


def _key(at):
    return round(at, 1)


def _parse(line):
    try:
        value = json.loads(line)
    except ValueError:
        # A last line a kill cut short.
        return None
    return value if isinstance(value, dict) else None
