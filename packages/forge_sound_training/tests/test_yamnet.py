import os
import tempfile
import unittest

import torch

from forge_sound_training.yamnet import YAMNet, _mel_matrix, _same_padding

from .fixtures import random_weights


class YAMNetTest(unittest.TestCase):
    def test_mel_matrix_is_tf_shaped(self):
        mel = _mel_matrix()
        self.assertEqual(mel.shape, (257, 64))
        self.assertTrue((mel >= 0).all())
        self.assertEqual(mel[0].sum(), 0)
        self.assertTrue((mel.sum(axis=0) > 0).all())

    def test_same_padding_matches_keras(self):
        self.assertEqual(_same_padding(96, 2), (0, 1))
        self.assertEqual(_same_padding(3, 2), (1, 1))
        self.assertEqual(_same_padding(48, 1), (1, 1))

    def test_one_window_is_one_patch_and_one_embedding(self):
        model = YAMNet().eval()
        samples = torch.randn(2, 15600) * 0.1
        self.assertEqual(model.features(samples).shape, (2, 1, 96, 64))
        self.assertEqual(model(samples).shape, (2, 1024))

    def test_loads_keras_weights(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "yamnet.h5")
            source = random_weights(path).eval()
            loaded = YAMNet().load_keras(path).eval()
        samples = torch.randn(1, 15600) * 0.1
        with torch.no_grad():
            torch.testing.assert_close(loaded(samples), source(samples))
