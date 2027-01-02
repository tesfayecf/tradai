# 0003: Minimal dependencies; platform code is our own

- **Status:** Superseded by [0061](0061-tinyasr-is-a-sixth-library.md)
- **Date:** 2026-12-06

## Context

Flutter has packages for recording, playback, foreground services, permissions, downloads, state
management and settings. Each adds code we do not control.

## Decision

Depend only on what we cannot reasonably write:

| Package | Why |
| --- | --- |
| `sherpa_onnx` | The inference runtime (VAD, ASR, TTS) and the ONNX Runtime library we reuse |
| `piper_phonemize` | Text to phonemes for Piper voices (espeak-ng); sherpa-onnx 2.0 no longer bundles it |
| `archive` | Pure-Dart `.tar.bz2` extraction of the packs as published |
| `ffi` | Dart team package for native memory, already required by the two runtimes |
| `material_ui` | Flutter team package that `flutter create` uses for Material widgets |

Everything else is ours: audio capture and playback, the foreground service, permissions and the
RAM query in Kotlin; downloads with `dart:io`; settings in a JSON file; state with `ChangeNotifier`;
the SentencePiece tokenizer and the Marian decoder in Dart.

## Rationale

The project owner asked for "minimal dependencies" and "code ownership and control" (2026-12-06).

## Alternatives considered

- **`record`, `audioplayers`, `flutter_foreground_task`, `permission_handler`, `background_downloader`,
  `shared_preferences`, `riverpod`:** each solves a small problem we can solve in less code, and two
  of them would fight over the audio session.
- **`flutter_onnxruntime` for translation:** would load a second copy of ONNX Runtime next to the one
  sherpa-onnx ships ([decision 0006](0006-opus-mt-onnx-through-our-own-ffi.md)).

## Consequences

- New dependencies need a row in this table (supersede this record) and a reason.
- We maintain the Kotlin (and later Swift) audio code ourselves.
