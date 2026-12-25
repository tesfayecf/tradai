"""Exports SpeechBrain's spoken language identifier for the app.

The model is `speechbrain/lang-id-voxlingua107-ecapa` (Apache-2.0): an ECAPA-TDNN over 60 log-mel
bands, trained on VoxLingua107, that scores 107 languages. The exported file takes raw 16 kHz mono
audio, so the app needs no feature code: the short-time Fourier transform is written as a
convolution, followed by SpeechBrain's own mel filters, decibels and mean normalization.

    python -I tool/lid/export.py MODEL_DIR OUT_DIR [TUNED.pt]

MODEL_DIR holds the repository's embedding_model.ckpt, classifier.ckpt and label_encoder.txt. TUNED.pt,
from tool/lid/train_kaggle.py, replaces the weights of the first two.
OUT_DIR gets model.onnx (input `audio` [1, samples], output `scores` [1, 107], log-softmax),
model.int8.onnx (the same with 8-bit weights) and labels.txt (one language code per line, in output
order). The script fails when the float export differs from SpeechBrain on audio of several lengths.
"""

import json
import math
import sys
from pathlib import Path

import numpy as np
import onnx
import onnxruntime as ort
import torch
from onnxruntime.quantization import QuantType, quantize_dynamic
from speechbrain.lobes.features import Fbank
from speechbrain.lobes.models import ECAPA_TDNN as ecapa
from speechbrain.lobes.models.Xvector import Classifier

LANGUAGES = 107


def load(source, tuned=None):
    embedding = ecapa.ECAPA_TDNN(
        60, channels=[1024] * 4 + [3072], kernel_sizes=[5, 3, 3, 3, 1],
        dilations=[1, 2, 3, 4, 1], attention_channels=128, lin_neurons=256)
    classifier = Classifier(
        input_shape=[None, None, 256], activation=torch.nn.LeakyReLU, lin_blocks=1,
        lin_neurons=512, out_neurons=LANGUAGES)
    for module, name in ((embedding, "embedding_model"), (classifier, "classifier")):
        weights = (torch.load(source / f"{name}.ckpt", weights_only=True, map_location="cpu") if tuned is None
                   else torch.load(tuned, weights_only=True, map_location="cpu")[name.removesuffix("_model")])
        module.load_state_dict(weights)
        module.eval()
    return Fbank(n_mels=60).eval(), embedding, classifier


class Identifier(torch.nn.Module):
    """SpeechBrain's pipeline with a Fourier transform every ONNX Runtime can run."""

    def __init__(self, fbank, embedding, classifier):
        super().__init__()
        stft, filters = fbank.compute_STFT, fbank.compute_fbanks
        n, self.hop = stft.n_fft, stft.hop_length
        assert stft.win_length == n and stft.center and stft.pad_mode == "constant"
        self.pad = n // 2
        angle = 2 * math.pi * torch.arange(n // 2 + 1)[:, None] * torch.arange(n)[None] / n
        basis = torch.cat([torch.cos(angle), -torch.sin(angle)]) * stft.window
        self.register_buffer("basis", basis[:, None])
        # The mel filters, read by passing the identity through SpeechBrain's own layer.
        log, filters.log_mel = filters.log_mel, False
        self.register_buffer("mel", filters(torch.eye(n // 2 + 1)[None])[0])
        filters.log_mel = log
        self.amin, self.top_db = filters.amin, filters.top_db
        assert filters.multiplier == 10 and filters.ref_value == 1.0
        self.embedding, self.classifier = embedding, classifier

    def forward(self, audio):
        x = torch.nn.functional.pad(audio[:, None], (self.pad, self.pad))
        real, imag = torch.nn.functional.conv1d(x, self.basis, stride=self.hop).chunk(2, dim=1)
        power = (real * real + imag * imag).transpose(1, 2)
        db = 10 * torch.log10(torch.clamp(power @ self.mel, min=self.amin))
        db = torch.maximum(db, db.amax(dim=(1, 2), keepdim=True) - self.top_db)
        return self.classifier(self.embedding(db - db.mean(1, keepdim=True))).squeeze(1)


def main(source, target, tuned=None):
    source, target = Path(source), Path(target)
    target.mkdir(parents=True, exist_ok=True)
    labels = {}
    for line in (source / "label_encoder.txt").read_text().splitlines():
        name, _, index = line.partition("=>")
        if index.strip().isdigit():
            labels[int(index)] = name.strip().strip("'").split(":")[0]
    assert sorted(labels) == list(range(LANGUAGES))
    (target / "labels.txt").write_text("".join(f"{labels[i]}\n" for i in range(LANGUAGES)))

    fbank, embedding, classifier = load(source, tuned)
    # One utterance fills its batch, so the padding mask is all ones; the original's would be
    # traced with a fixed length.
    ecapa.length_to_mask = lambda length, max_len=None, dtype=None, device=None: torch.ones(
        1, max_len, dtype=dtype)
    model = Identifier(fbank, embedding, classifier).eval()
    path = target / "model.onnx"
    with torch.inference_mode():
        torch.onnx.export(
            model, (torch.randn(1, 40000),), str(path), input_names=["audio"],
            output_names=["scores"], dynamic_axes={"audio": {1: "samples"}},
            opset_version=17, dynamo=False)
        session = ort.InferenceSession(str(path))
        for samples in (8000, 16000, 33333, 80000):
            audio = torch.randn(1, samples, generator=torch.Generator().manual_seed(samples)) * 0.05
            features = fbank(audio)
            expected = classifier(embedding(features - features.mean(1, keepdim=True)))
            got = session.run(None, {"audio": audio.numpy()})[0]
            worst = float(np.abs(got - expected.reshape(1, -1).numpy()).max())
            print(f"{samples} samples: largest difference {worst:.5f}")
            if worst > 0.01:
                sys.exit("the export does not match SpeechBrain")
    # The Fourier transform and the mel filters stay in float: the power they read spans many
    # orders of magnitude, and 8 bits of it lose the language (62 % right instead of 98 %).
    front = [node.name for node in onnx.load(path).graph.node
             if node.op_type in ("Conv", "MatMul") and not node.name.startswith(("/embedding", "/classifier"))]
    assert len(front) == 2, front
    quantize_dynamic(path, target / "model.int8.onnx", weight_type=QuantType.QInt8,
                     per_channel=True, nodes_to_exclude=front)
    print(json.dumps({p.name: p.stat().st_size for p in sorted(target.iterdir())}))


if __name__ == "__main__":
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    main(*sys.argv[1:])
