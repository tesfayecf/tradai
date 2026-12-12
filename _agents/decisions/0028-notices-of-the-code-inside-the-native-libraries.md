# 0028: The licences page shows the notices of the code inside the native libraries

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

[Decision 0027](0027-licences-of-the-models-and-native-libraries.md) left two items open: ONNX
Runtime's `ThirdPartyNotices` was not shown, and the code that sherpa-onnx links statically was
"not checked one by one". Both are in the shipped `.so` files, so their licences ask for their
notices to travel with the binary. Neither `sherpa_onnx`'s `LICENSE` nor the packages
`sherpa_onnx_android_*` carry them (each holds Apache-2.0 only), and Flutter's licence collector
reads only the `LICENSE` files of Dart packages.

What was read (2026-12-12), all from primary sources:

- **Version of the build.** `pubspec.lock` pins `sherpa_onnx` and the four
  `sherpa_onnx_android_*` packages at 2.0.3. The `libonnxruntime.so` inside them reports ONNX Runtime
  1.28.2 and is byte-identical (SHA-256 `33847ad4…cf2da1`) to `jni/arm64-v8a/libonnxruntime.so` of
  `onnxruntime-android-1.28.2.zip` from the release `v1.28.2` of `csukuangfj/onnxruntime-libs`,
  which `cmake/onnxruntime-android-aarch64.cmake` of sherpa-onnx's tag `v2.0.3` downloads. Its
  embedded build paths say it was built from `onnxruntime-libs`, so it is a build by that project,
  not Microsoft's own package.
- **What sherpa-onnx links.** `sherpa-onnx/csrc/CMakeLists.txt` of the tag `v2.0.3` links
  `kaldi-native-fbank-core`, `utf8proc`, `kaldi-decoder-core`, `kaldi-hmm-gmm-core`,
  `ssentencepiece_core`, `fstfar fst` (OpenFst) and `onnxruntime` into `sherpa-onnx-core`; the
  top-level `CMakeLists.txt` also includes `kaldi-native-io`, `kaldifst`, `nlohmann/json` and
  (with speaker diarization, which the library has) `hclust-cpp`. The libraries those pull in
  (`kissfft`, Eigen 5.0.1) come from their own `cmake/*.cmake`.
  The build's `libsherpa-onnx-c-api.so` for arm64 has the build paths of seven of them
  (`_deps/kaldi_hmm_gmm-src`, `simple-sentencepiece-src`, `kaldifst-src`, `kaldi_native_io-src`,
  `kaldi_native_fbank-src`, `openfst-src`, `kaldi_decoder-src`) and the type names of
  `nlohmann::json` and `fastcluster`. The library is stripped, so utf8proc, KISS FFT and Eigen are
  not visible in it; they are linked or included by the source files that the build compiles
  (`text-utils.cc`, `ten-vad-model.cc` and `math.cc`, `fast-clustering.cc`).
- **Needed libraries.** The `NEEDED` entries of `libsherpa-onnx-c-api.so` are `libandroid`,
  `liblog`, `libonnxruntime`, `libm`, `libdl` and `libc`: the C++ runtime (LLVM libc++, NDK) is
  linked statically.
- **Licence of each**, from the `LICENSE` or `COPYING` of the version in the build's `cmake` file:

  | Component | Version | Licence |
  | --- | --- | --- |
  | sherpa-onnx | 2.0.3 | Apache-2.0 |
  | kaldi-native-fbank, kaldi_native_io, kaldifst, kaldi-decoder, kaldi-hmm-gmm | 1.23.1, 1.23.2, 1.9.0, 0.4.0, 1.2.1 | Apache-2.0 (Kaldi-derived files; no `NOTICE` file) |
  | simple-sentencepiece | 0.7 | Apache-2.0; its `darts.h` is darts-clone (BSD 2-clause) and its `threadpool.h` is ThreadPool (zlib-style) |
  | OpenFst | 1.8.5 (fork tag `v1.8.5-2026-07-09`) | Apache-2.0, Google LLC |
  | Eigen | 5.0.1 | MPL-2.0; one function BSD-3 (Willow Garage), one header Apache-2.0 (TensorFlow Authors) |
  | KISS FFT | commit `febd4ca` | BSD-3-Clause |
  | hclust-cpp (fastcluster) | tag `2026-02-25` | BSD 2-clause |
  | nlohmann/json | 3.12.0 | MIT |
  | utf8proc | 2.12.0 | MIT, with the Unicode data licence for its tables |
  | libc++ and libc++abi (Android NDK; the `.comment` section of `libonnxruntime.so` names clang 18.0.4, the sherpa library has none) | | Apache-2.0 with LLVM Exceptions |

  sherpa-onnx's own source has files that say they are copied from k2 or icefall (Apache-2.0); a
  search of `csrc` and `c-api` of the tag for licence words and "copied from" found no other
  third-party code with a licence of its own.
- **ONNX Runtime's own file.** `ThirdPartyNotices.txt` at the tag `v1.28.2` of
  `microsoft/onnxruntime` is 325 KB, 67 components after the header, among them Intel MKL, pybind11,
  NumPy and OpenSSL that this build does not appear to contain. The binary has symbols and build
  paths of protobuf, abseil, re2, ONNX and Arm KleidiAI.
- **Other native code.** `libpiper_phonemize_core.so` needs only `libandroid`, `liblog`, `libm`,
  `libdl` and `libc`, and holds espeak-ng: GPL-3.0, the licence of the app
  ([decision 0007](0007-piper-voices-and-gpl-licence.md)), and the `piper_phonemize` package's
  `LICENSE` is that text. `ffi` and `archive` are Dart packages whose `LICENSE` Flutter collects.

## Decision

- **ONNX Runtime's `ThirdPartyNotices.txt` is bundled unchanged** as the asset
  `assets/licences/onnxruntime-third-party-notices.txt` (the first asset of the app, a text file
  and not a model), split at its `_____` lines into one entry per component under the package
  "ONNX Runtime", and read from the asset bundle only when the licences page opens.
- **A notice for sherpa-onnx and each library it links**, in `lib/app/sherpa_onnx_notices.dart`,
  under the package "sherpa-onnx": names, versions, source addresses, copyright lines, and the full
  text of every licence that is not Apache-2.0. The Apache-2.0 text is given once, by the
  `sherpa_onnx` entry that Flutter already collects, and the entries point to it.
- **A test ties them to the version:** the notices are for `sherpa_onnx` 2.0.3 and its four Android
  packages. A new version fails the test until the notices are checked again.

## Rationale

- **Requirements of the licences:** MIT, BSD and the Unicode licence need the copyright and
  permission notice in copies and binary distributions; Apache-2.0 section 4 needs a copy of the
  licence and the notices of the files; MPL-2.0 needs the recipient to be told where the source of
  the covered files is.
- **Why the whole ONNX Runtime file:** which of its 67 components are in this build is not
  recorded anywhere that was found. The binary shows only some of them, and choosing by symbols
  would risk dropping a notice. The file is 31 KB with `gzip -9`.
- **Why not one asset for everything:** the sherpa-onnx notices are about 20 KB of text that
  changes only with the version, and a Dart constant is tested without a bundle.
- **A text asset is not a bundled model:** [AGENTS.md](../../AGENTS.md) says packs are downloaded,
  never bundled; this file is a licence text.

## Alternatives considered

- **Pruning ONNX Runtime's file to the components the build links:** rejected for the reason
  above. Revisit if a build log that lists the linked third-party code becomes available.
- **Linking the notices instead of showing them:** rejected. MIT and BSD ask for the text in the
  distribution, and the app works offline.
- **Reading the notices from the build's `.so`:** they are not in it.

## Consequences

- The licences page has three groups of native-library text: "ONNX Runtime" (the Microsoft MIT
  notice and 68 entries from its file), "sherpa-onnx" (10 entries), and the Dart packages that
  Flutter collects. Opening the page loads 325 KB.
- The APK carries one text asset (325 KB, 31 KB compressed).
- Updating `sherpa_onnx` means redoing this audit from the new tag's `cmake/*.cmake` and replacing
  the asset with the `ThirdPartyNotices.txt` of the ONNX Runtime version in the new package.
- **Not verified:** which ONNX Runtime components `csukuangfj/onnxruntime-libs` compiled in; that
  the other three ABIs (`armeabi-v7a`, `x86`, `x86_64`) are built from the same sources (only the
  arm64 libraries were opened); the exact versions of the Eigen and KISS FFT code (taken from the
  `cmake` files, not from the stripped binary).
