import os
import tempfile
import unittest
from unittest import mock

import numpy as np

from forge_sound_training import audio


class DecodeTest(unittest.TestCase):
    def test_reads_a_16k_mono_wav_as_is(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "a.wav")
            audio.write_wav(path, np.zeros(1600, dtype=np.float32))
            with open(path, "rb") as f:
                samples = audio.decode(f.read(), ".wav")
        self.assertEqual(samples.shape, (1600,))

    def test_a_clip_no_decoder_can_read_is_a_clip_error(self):
        def convert(command, **kwargs):
            return mock.Mock(returncode=1)

        with (
            mock.patch.object(audio.shutil, "which", return_value="/bin/tool"),
            mock.patch.object(audio.subprocess, "run", convert),
        ):
            with self.assertRaises(audio.ClipError):
                audio.decode(b"not audio", ".m4a")

    def test_a_decoder_output_that_is_no_wav_is_a_clip_error(self):
        def convert(command, **kwargs):
            with open(command[-1], "wb") as f:
                f.write(b"RIFF\0\0\0\0WAVEfmt \x10\0\0\0\x01\0")
            return mock.Mock(returncode=0)

        with (
            mock.patch.object(audio.shutil, "which", return_value="/bin/tool"),
            mock.patch.object(audio.subprocess, "run", convert),
        ):
            with self.assertRaises(audio.ClipError):
                audio.decode(b"not audio", ".m4a")
