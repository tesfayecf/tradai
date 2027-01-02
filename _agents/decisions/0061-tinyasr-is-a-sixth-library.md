# 0061: TinyASR is a sixth library, built from its source

- **Status:** Accepted
- **Date:** 2026-12-31

## Context

[Decision 0003](0003-minimal-dependencies-own-platform-code.md) allows five packages and asks for a new record when one is added.
[Decision 0060](0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md) uses models that only TinyASR's own engine runs.

## Decision

Depend only on what we cannot reasonably write:

| Dependency | Why |
| --- | --- |
| `sherpa_onnx` | The inference runtime (VAD, ASR, TTS) and the ONNX Runtime library we reuse |
| `piper_phonemize` | Text to phonemes for Piper voices (espeak-ng); sherpa-onnx 2.0 no longer bundles it |
| `archive` | Pure-Dart `.tar.bz2` extraction of the packs as published |
| `ffi` | Dart team package for native memory, already required by the runtimes |
| `material_ui` | Flutter team package that `flutter create` uses for Material widgets |
| TinyASR (`libtinyasr.so`, not a package) | The recognizers of Russian, Ukrainian and Slovak (decision 0060) |

Everything else stays ours, as decision 0003 says.

TinyASR is **built from its source** by `tool/tinyasr/build.sh`, at a fixed commit and with a fixed Rust in `.sdk/rust`. It has no
dependency but Rust's standard library. The result is not in git: `tool/setup_sdk.sh` makes it, and the Android build stops when it is
missing. Our binding is `lib/core/tinyasr/tinyasr_api.dart`.

## Rationale

The project owner asked for "minimal dependencies" and "code ownership and control" (2026-12-06), and for whatever improves the quality of
the models (2026-12-31). TinyASR publishes its models in a format of its own, with a recognizer, a voice detector and an end-of-turn head in one
engine of 15,000 lines of Rust; writing that again would be far more code to own than binding eleven C functions.

## Alternatives considered

- **Libraries built by TinyASR's author:** faster to set up, but nobody could tell what is in them, and the paths and flags would not be ours.
- **The library in git:** 0.7 to 1.4 MB for each of three processors at every change; `.gitignore` keeps built files out.
- **Converting the models to ONNX:** no exporter exists, and the result would need its own decoder and checks.

## Consequences

- Setting up the toolchain also installs Rust (about 1 GB in `.sdk/`) and compiles for some minutes.
- The app grows by 0.7 to 1.4 MB for each processor.
- To update TinyASR: change `COMMIT` in the script, the catalog's `_tinyAsrModels`, the version check of the binding if the C API changed, and
  the notices (`lib/app/tinyasr_notices.dart`). Tests fail while they differ.
- iOS will need the library as a static one.
