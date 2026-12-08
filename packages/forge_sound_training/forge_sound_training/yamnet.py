"""YAMNet in PyTorch, from Google's released Keras weights (Apache 2.0).

The log-mel front end is written as a convolution and matrix products, so
the whole model, from raw samples to class scores, exports to Core ML and
TFLite with no audio operations the converters lack. It follows the
reference's features.py and yamnet.py (tensorflow/models,
research/audioset/yamnet): 16 kHz, 25 ms periodic Hann frames every 10 ms,
a 512-point FFT, 64 HTK mel bands over 125-7500 Hz, log(mel + 0.001), and
one 96 x 64 patch per 0.975 s window.
"""

import math

import numpy as np
import torch
from torch import nn
from torch.nn import functional as F

SAMPLE_RATE = 16000
WINDOW_SAMPLES = 15600
EMBEDDING_SIZE = 1024
WEIGHTS_URL = "https://storage.googleapis.com/audioset/yamnet.h5"
WEIGHTS_SHA256 = "13c3308955bbfaef262f175ac9c40e47b134573a93984f009220dd7cc12a1744"

_FRAME = 400
_HOP = 160
_FFT = 512
_MELS = 64
_BN_EPSILON = 1e-4
# (stride, output channels) of the separable convolutions after layer 1.
_SEPARABLE = (
    [(1, 64), (2, 128), (1, 128), (2, 256), (1, 256), (2, 512)]
    + [(1, 512)] * 5
    + [
        (2, 1024),
        (1, 1024),
    ]
)


def _mel_matrix():
    """tf.signal.linear_to_mel_weight_matrix(64, 257, 16000, 125, 7500)."""

    def mel(hz):
        return 1127.0 * np.log1p(np.asarray(hz, dtype=np.float64) / 700.0)

    bins = _FFT // 2 + 1
    spectrum = mel(np.linspace(0, SAMPLE_RATE / 2, bins)[1:])[:, None]
    edges = np.linspace(mel(125.0), mel(7500.0), _MELS + 2)
    lower, center, upper = edges[:-2], edges[1:-1], edges[2:]
    rising = (spectrum - lower) / (center - lower)
    falling = (upper - spectrum) / (upper - center)
    weights = np.maximum(0.0, np.minimum(rising, falling))
    return np.vstack([np.zeros((1, _MELS)), weights]).astype(np.float32)


class LogMel(nn.Module):
    """Samples [batch, 15600] to log-mel patches [batch, 1, 96, 64]."""

    def __init__(self):
        super().__init__()
        n = np.arange(_FRAME)
        window = 0.5 - 0.5 * np.cos(2 * math.pi * n / _FRAME)
        k = np.arange(_FFT // 2 + 1)[:, None]
        angle = 2 * math.pi * k * n[None, :] / _FFT
        kernels = np.concatenate([window * np.cos(angle), -window * np.sin(angle)])
        self.register_buffer("dft", torch.tensor(kernels[:, None, :], dtype=torch.float32))
        self.register_buffer("mel", torch.tensor(_mel_matrix()))

    def forward(self, samples):
        spectrum = F.conv1d(samples.unsqueeze(1), self.dft, stride=_HOP)
        real, imag = spectrum.split(_FFT // 2 + 1, dim=1)
        magnitude = torch.sqrt(real * real + imag * imag)
        mel = torch.matmul(magnitude.transpose(1, 2), self.mel)
        return torch.log(mel + 0.001).unsqueeze(1)


def _same_padding(size, stride):
    out = -(-size // stride)
    total = max((out - 1) * stride + 3 - size, 0)
    return total // 2, total - total // 2


class _Conv(nn.Module):
    """A 3 x 3 (or depthwise) or 1 x 1 convolution, batch norm without
    scale, ReLU; padded as Keras' 'same' for an input of [size] (height,
    width), fixed so the exported graph holds no shape arithmetic."""

    def __init__(self, inputs, outputs, kernel, stride, size, groups=1):
        super().__init__()
        top, bottom = _same_padding(size[0], stride) if kernel == 3 else (0, 0)
        left, right = _same_padding(size[1], stride) if kernel == 3 else (0, 0)
        self.padding = (left, right, top, bottom)
        self.size = (-(-size[0] // stride), -(-size[1] // stride))
        self.conv = nn.Conv2d(inputs, outputs, kernel, stride, groups=groups, bias=False)
        self.bn = nn.BatchNorm2d(outputs, eps=_BN_EPSILON)

    def forward(self, x):
        if any(self.padding):
            x = F.pad(x, self.padding)
        return F.relu(self.bn(self.conv(x)))


class YAMNet(nn.Module):
    """Samples [batch, 15600] at 16 kHz to embeddings [batch, 1024]."""

    def __init__(self):
        super().__init__()
        self.features = LogMel()
        layers = [_Conv(1, 32, 3, 2, (96, _MELS))]
        channels = 32
        for stride, outputs in _SEPARABLE:
            layers.append(_Conv(channels, channels, 3, stride, layers[-1].size, groups=channels))
            layers.append(_Conv(channels, outputs, 1, 1, layers[-1].size))
            channels = outputs
        self.layers = nn.Sequential(*layers)

    def forward(self, samples):
        return self.layers(self.features(samples)).mean(dim=(2, 3))

    def load_keras(self, path):
        """Loads yamnet.h5, Google's release of the reference weights."""
        import h5py

        convs = [m for m in self.layers]
        names = ["layer1/conv"]
        for i in range(2, 15):
            names += [f"layer{i}/depthwise_conv", f"layer{i}/pointwise_conv"]
        with h5py.File(path, "r") as f:

            def read(layer, weight):
                return torch.tensor(np.asarray(f[layer][layer][weight + ":0"]))

            for module, name in zip(convs, names, strict=True):
                if "depthwise" in name:
                    kernel = read(name, "depthwise_kernel").permute(2, 3, 0, 1)
                else:
                    kernel = read(name, "kernel").permute(3, 2, 0, 1)
                module.conv.weight.data.copy_(kernel)
                bn = name + "/bn"
                module.bn.weight.data.fill_(1.0)
                module.bn.bias.data.copy_(read(bn, "beta"))
                module.bn.running_mean.copy_(read(bn, "moving_mean"))
                module.bn.running_var.copy_(read(bn, "moving_variance"))
        return self
