"""Clips to 16 kHz mono samples, and samples to the model's windows."""

import os
import shutil
import struct
import subprocess
import tempfile
import wave

import numpy as np

from .config import TrainingError
from .yamnet import SAMPLE_RATE, WINDOW_SAMPLES

# SoundAnalysis' default overlap (0.5): a window every half window.
HOP_SAMPLES = WINDOW_SAMPLES // 2


class ClipError(Exception):
    """One clip could not be decoded; a run leaves it out and goes on."""


def decode(data, suffix):
    """The clip's samples, float32 in [-1, 1] at 16 kHz mono. A 16 kHz mono
    16-bit WAV is read as is; anything else (the segments' AAC) goes
    through afconvert (macOS) or ffmpeg. Raises [ClipError] for a clip
    neither can read."""
    with tempfile.TemporaryDirectory() as folder:
        source = os.path.join(folder, "clip" + suffix)
        with open(source, "wb") as f:
            f.write(data)
        if suffix == ".wav":
            samples = _read_wav(source)
            if samples is not None:
                return samples
        target = os.path.join(folder, "clip16k.wav")
        if shutil.which("afconvert"):
            command = ["afconvert", "-f", "WAVE", "-d", f"LEI16@{SAMPLE_RATE}", "-c", "1"]
            command += [source, target]
        elif shutil.which("ffmpeg"):
            command = ["ffmpeg", "-loglevel", "error", "-i", source, "-ac", "1"]
            command += ["-ar", str(SAMPLE_RATE), "-c:a", "pcm_s16le", target]
        else:
            raise TrainingError("Decoding needs afconvert or ffmpeg")
        # Its output names the files; nothing of it is shown.
        if subprocess.run(command, capture_output=True).returncode != 0:
            raise ClipError("A clip could not be decoded")
        samples = _read_wav(target)
        if samples is None:
            raise ClipError("A clip could not be decoded")
        return samples


def _read_wav(path):
    """16 kHz mono 16-bit PCM samples, plain or extensible (afconvert
    writes that); None for any other WAV."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
        return None
    at, fmt, pcm = 12, None, None
    while at + 8 <= len(data):
        name, size = data[at : at + 4], struct.unpack("<I", data[at + 4 : at + 8])[0]
        if name == b"fmt ":
            if size < 16 or at + 24 > len(data):
                return None
            fmt = struct.unpack("<HHIIHH", data[at + 8 : at + 24])
        elif name == b"data":
            pcm = data[at + 8 : at + 8 + size]
        at += 8 + size + (size & 1)
    if fmt is None or pcm is None:
        return None
    tag, channels, rate, _, _, bits = fmt
    if tag not in (1, 0xFFFE) or channels != 1 or rate != SAMPLE_RATE or bits != 16:
        return None
    return np.frombuffer(pcm[: len(pcm) // 2 * 2], dtype="<i2").astype(np.float32) / 32768.0


def windows(samples):
    """The windows SoundAnalysis gives the model: 0.975 s every half
    window; a clip shorter than one is padded with silence."""
    if len(samples) < WINDOW_SAMPLES:
        samples = np.pad(samples, (0, WINDOW_SAMPLES - len(samples)))
    starts = range(0, len(samples) - WINDOW_SAMPLES + 1, HOP_SAMPLES)
    return np.stack([samples[s : s + WINDOW_SAMPLES] for s in starts])


def write_wav(path, samples):
    """Writes 16 kHz mono 16-bit samples (tests and synthetic clips)."""
    pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SAMPLE_RATE)
        f.writeframes(pcm.tobytes())
