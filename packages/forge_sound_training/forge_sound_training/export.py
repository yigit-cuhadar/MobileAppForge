"""The candidate as files: a Core ML sound classifier for iOS and TFLite
for Android, the same weights in both.

The Core ML file is what forge_night_capture's iOS side loads: one
`.mlmodel` (a neural network, as an ML program would be a folder) that
`SNClassifySoundRequest(mlModel:)` takes, a classifier whose input,
`audioSamples`, is 15600 float samples, which SoundAnalysis reads as
0.975 s at 16 kHz, and whose class labels are the config's labels."""

import numpy as np
import torch

from .yamnet import WINDOW_SAMPLES


class _Single(torch.nn.Module):
    """[15600] to [labels]: SoundAnalysis gives one window, unbatched."""

    def __init__(self, classifier):
        super().__init__()
        self.classifier = classifier

    def forward(self, samples):
        return self.classifier(samples.unsqueeze(0))[0]


def core_ml(classifier, labels, model_id, path):
    import coremltools as ct
    from coremltools.models.neural_network import quantization_utils

    traced = torch.jit.trace(_Single(classifier).eval(), torch.zeros(WINDOW_SAMPLES))
    model = ct.convert(
        traced,
        inputs=[ct.TensorType(name="audioSamples", shape=(WINDOW_SAMPLES,), dtype=np.float32)],
        classifier_config=ct.ClassifierConfig(list(labels)),
        convert_to="neuralnetwork",
        minimum_deployment_target=ct.target.iOS14,
    )
    # Half-precision weights: half the download, as Core ML computes in
    # half precision on the device anyway.
    model = quantization_utils.quantize_weights(model, nbits=16)
    model.short_description = model_id
    model.save(path)


def tflite(classifier, path):
    import litert_torch

    sample = (torch.zeros(1, WINDOW_SAMPLES),)
    litert_torch.convert(classifier.eval(), sample).export(path)
