"""The exported files against the PyTorch model: Core ML through
SoundAnalysis, as the phone runs it, and TFLite through LiteRT. Slow and
macOS only: run with FORGE_SOUND_TRAINING_EXPORT=1 (tools/check.sh does on
a Mac)."""

import os
import shutil
import subprocess
import tempfile
import unittest

import numpy as np
import torch

from forge_sound_training import audio, evaluate, export
from forge_sound_training.train import Classifier
from forge_sound_training.yamnet import YAMNet

from .fixtures import config, random_weights, sound


@unittest.skipUnless(os.environ.get("FORGE_SOUND_TRAINING_EXPORT"), "slow; macOS")
class ExportTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.mkdtemp()
        weights = os.path.join(cls.folder, "yamnet.h5")
        random_weights(weights)
        torch.manual_seed(0)
        cls.classifier = Classifier(YAMNet().load_keras(weights), torch.nn.Linear(1024, 4)).eval()
        cls.config = config()

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.folder)

    def test_sound_analysis_takes_the_core_ml_file_and_agrees(self):
        model = os.path.join(self.folder, "m.mlmodel")
        export.core_ml(self.classifier, self.config.labels, "test-1", model)
        clip = np.concatenate([sound("snoring", 1.5), sound("speech", 2.0)])
        path = os.path.join(self.folder, "clip.wav")
        audio.write_wav(path, clip)
        analysis = evaluate.SoundAnalysis(self.folder)
        found = analysis.confidences(model, [path, os.path.join(self.folder, "none.wav")])
        self.assertIsNone(found[1])
        with torch.no_grad():
            samples = torch.from_numpy(audio.windows(audio.decode(open(path, "rb").read(), ".wav")))
            expected = self.classifier(samples).max(0).values
        self.assertEqual(sorted(found[0]), sorted(self.config.labels))
        for i, label in enumerate(self.config.labels):
            self.assertAlmostEqual(found[0][label], float(expected[i]), delta=0.02)
        builtin = analysis.confidences(None, [path])[0]
        self.assertIn("speech", builtin)

    def test_tflite_agrees(self):
        from ai_edge_litert.interpreter import Interpreter

        path = os.path.join(self.folder, "m.tflite")
        export.tflite(self.classifier, path)
        interpreter = Interpreter(model_path=path)
        interpreter.allocate_tensors()
        samples = torch.from_numpy(sound("cough", 0.975, seed=3)[None, :15600])
        interpreter.set_tensor(interpreter.get_input_details()[0]["index"], samples.numpy())
        interpreter.invoke()
        found = interpreter.get_tensor(interpreter.get_output_details()[0]["index"])
        with torch.no_grad():
            np.testing.assert_allclose(found, self.classifier(samples).numpy(), atol=1e-4)

    def test_decodes_aac_segments(self):
        wav = os.path.join(self.folder, "tone.wav")
        audio.write_wav(wav, sound("snoring", 2.0))
        m4a = os.path.join(self.folder, "tone.m4a")
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", wav, m4a], check=True)
        with open(m4a, "rb") as f:
            samples = audio.decode(f.read(), ".m4a")
        self.assertAlmostEqual(len(samples) / 16000, 2.0, delta=0.1)
        self.assertGreater(float(np.abs(samples).max()), 0.3)
