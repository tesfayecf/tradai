"""Round-trip word errors of synthesized speech: recognizes WAV files and compares to the text.

    python -I tool/bench/tts_score.py SENTENCES.txt WAV_DIR JUDGE_PACK [streaming]

WAV_DIR holds 0.wav, 1.wav, ... made by `tool/bench/tts_synth.dart` from SENTENCES.txt (one
sentence per line). JUDGE_PACK is a recognizer pack folder (encoder/decoder/joiner int8 files and
tokens.txt); with `streaming` it is a streaming transducer (the Slovak Zipformer), otherwise an
offline NeMo transducer. SHOW=1 prints the worst sentences.
"""

import os
import sys
from pathlib import Path

import numpy as np
import sherpa_onnx
import soundfile as sf

sys.path.insert(0, str(Path(__file__).resolve().parent))
from asr_bench import edits, norm  # noqa: E402

SAMPLE_RATE = 16000


def load_judge(pack: str, streaming: bool):
    files = dict(
        encoder=f"{pack}/encoder.int8.onnx",
        decoder=f"{pack}/decoder.int8.onnx",
        joiner=f"{pack}/joiner.int8.onnx",
        tokens=f"{pack}/tokens.txt",
        num_threads=4,
    )
    if not streaming:
        recognizer = sherpa_onnx.OfflineRecognizer.from_transducer(model_type="nemo_transducer", **files)

        def recognize(audio: np.ndarray) -> str:
            stream = recognizer.create_stream()
            stream.accept_waveform(SAMPLE_RATE, audio)
            recognizer.decode_stream(stream)
            return stream.result.text

        return recognize
    recognizer = sherpa_onnx.OnlineRecognizer.from_transducer(
        decoding_method="modified_beam_search", enable_endpoint_detection=False, **files
    )

    def recognize_streaming(audio: np.ndarray) -> str:
        stream = recognizer.create_stream()
        stream.accept_waveform(SAMPLE_RATE, audio)
        stream.accept_waveform(SAMPLE_RATE, np.zeros(SAMPLE_RATE * 3 // 2, dtype=np.float32))
        while recognizer.is_ready(stream):
            recognizer.decode_stream(stream)
        return recognizer.get_result(stream)

    return recognize_streaming


def main(sentences_file: str, wav_dir: str, pack: str, streaming: bool) -> None:
    recognize = load_judge(pack, streaming)
    sentences = [l.strip() for l in open(sentences_file, encoding="utf-8") if l.strip()]
    errors = words = 0
    worst = []
    for i, sentence in enumerate(sentences):
        path = Path(wav_dir) / f"{i}.wav"
        if not path.exists():
            continue
        audio, rate = sf.read(path, dtype="float32")
        if rate != SAMPLE_RATE:
            positions = np.arange(0, len(audio), rate / SAMPLE_RATE)
            audio = np.interp(positions, np.arange(len(audio)), audio).astype(np.float32)
        heard = recognize(audio)
        ref, hyp = norm(sentence), norm(heard)
        e = edits(ref, hyp)
        errors += e
        words += len(ref)
        worst.append((e / max(1, len(ref)), sentence, heard))
    print(f"{wav_dir}: WER {100 * errors / words:.2f}% over {words} words")
    if os.environ.get("SHOW"):
        for rate, sentence, heard in sorted(worst, reverse=True)[:4]:
            print(f"  {rate:.2f} REF {sentence}\n       HYP {heard}")


if __name__ == "__main__":
    if len(sys.argv) not in (4, 5):
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3], len(sys.argv) == 5 and sys.argv[4] == "streaming")
