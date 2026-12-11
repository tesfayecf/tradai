"""Exports a Piper voice from rhasspy/piper-voices to the layout the app reads.

The voices the sherpa-onnx `tts-models` release ships are the old versions, most of them fine-tuned
from the Lessac voice, whose licence excludes commercial use (see decision 0026). Piper has since
retrained many voices from CC0 or CC BY bases under the same names; this script packs those.

The layout is the sherpa-onnx one: `<voice>.onnx` (dynamically quantized to 8 bits unless `--fp32`,
with the metadata sherpa-onnx reads), `<voice>.onnx.json`, `tokens.txt` and `MODEL_CARD`.

Piper 1.5 merges some vowel pairs into one phoneme id (`vowel_clusters` in the `.onnx.json`).
sherpa-onnx takes one token per code point, so each cluster gets a private-use code point,
U+E000 plus its index in `vowel_clusters`, in `tokens.txt`; `Synthesizer` replaces the pairs in the
phonemes with the same code points.

    python -I tool/piper/export_voice.py de/de_DE/thorsten/medium OUT_DIR
    python -I tool/piper/export_voice.py es/es_ES/sharvard/medium OUT_DIR --fp32

The file sizes are printed as JSON, for the catalog.
"""

import json
import sys
import tempfile
import urllib.request
from pathlib import Path

import onnx
from onnxruntime.quantization import QuantType, quantize_dynamic

# Commit of rhasspy/piper-voices the voices are taken from (never `main`: voices are retrained).
REVISION = "a71e68ee0ba811eb9dccd018bcc7c824aaf3ac3e"
BASE = f"https://huggingface.co/rhasspy/piper-voices/resolve/{REVISION}"
CLUSTER_BASE = 0xE000


def fetch(url: str, to: Path) -> None:
    with urllib.request.urlopen(url) as r, open(to, "wb") as f:
        while chunk := r.read(1 << 20):
            f.write(chunk)


def tokens_text(config: dict) -> str:
    """tokens.txt: one `token id` line per phoneme, clusters as private-use code points."""
    clusters = ["".join(c) for c in config.get("vowel_clusters", [])]
    lines = []
    for symbol, ids in config["phoneme_id_map"].items():
        if symbol in clusters:
            symbol = chr(CLUSTER_BASE + clusters.index(symbol))
        elif len(symbol) != 1:
            raise SystemExit(f"phoneme {symbol!r} is not a single code point or a vowel cluster")
        lines.append((ids[0], f"{symbol} {ids[0]}"))
    return "\n".join(line for _, line in sorted(lines)) + "\n"


def export(voice: str, out: Path, fp32: bool) -> dict:
    """`voice` is `<lang>/<lang_REGION>/<name>/<quality>`, as in the piper-voices repository."""
    lang, locale, name, quality = voice.split("/")
    stem = f"{locale}-{name}-{quality}"
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(tmp) / f"{stem}.onnx"
        fetch(f"{BASE}/{voice}/{stem}.onnx", source)
        fetch(f"{BASE}/{voice}/{stem}.onnx.json", out / f"{stem}.onnx.json")
        fetch(f"{BASE}/{voice}/MODEL_CARD", out / "MODEL_CARD")
        config = json.loads((out / f"{stem}.onnx.json").read_text(encoding="utf-8"))
        if config.get("piper_version", "0") < "1.5":
            raise SystemExit(f"{voice} was not retrained: its MODEL_CARD must name a CC0/CC BY base")
        model = source
        if not fp32:
            model = Path(tmp) / f"{stem}.int8.onnx"
            quantize_dynamic(str(source), str(model), weight_type=QuantType.QUInt8)
        proto = onnx.load(str(model))
        for key, value in {
            "model_type": "vits",
            "comment": "piper",
            "language": config["language"]["name_english"],
            "voice": config["espeak"]["voice"],
            "has_espeak": "1",
            "n_speakers": str(config["num_speakers"]),
            "sample_rate": str(config["audio"]["sample_rate"]),
        }.items():
            entry = proto.metadata_props.add()
            entry.key, entry.value = key, value
        onnx.save(proto, str(out / f"{stem}.onnx"))
    (out / "tokens.txt").write_text(tokens_text(config), encoding="utf-8")
    card = (out / "MODEL_CARD").read_text(encoding="utf-8").rstrip()
    (out / "MODEL_CARD").write_text(
        f"{card}\n\n## Export\n\nPacked by Tradai from rhasspy/piper-voices at {REVISION}"
        f"{', weights as published' if fp32 else ', weights quantized to 8 bits'}; "
        "tokens.txt maps each vowel cluster to a private-use code point.\n",
        encoding="utf-8",
    )
    return {p.name: p.stat().st_size for p in sorted(out.iterdir())}


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--fp32"]
    if len(args) != 2:
        raise SystemExit(__doc__)
    print(json.dumps(export(args[0], Path(args[1]), "--fp32" in sys.argv), indent=2))
