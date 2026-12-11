# 0024: XNNPACK is not available, and the translation models stay as they are

- **Status:** Accepted
- **Date:** 2026-12-11

## Context

The project owner asked to enable XNNPACK (ONNX Runtime's execution provider with NEON kernels for
float operators) and to try quantizing the models, to make inference faster on budget phones.
Everything below was measured on an x86 computer; **nothing on an ARM phone**.

## Decision

- `OrtRuntime.open(xnnpack: true)` asks for XNNPACK through `SessionOptionsAppendExecutionProvider`
  (function 216 of `OrtApi`, found with `offsetof` against the ONNX Runtime 1.16 header, as the other
  indices). When the library has no XNNPACK the CPU provider runs the model. **The app does not turn
  it on**, because no library we ship has it.
- The translation models keep their current quantization (per-channel, unsigned 8-bit weights,
  `reduce_range`). They are not re-exported.

## Rationale

XNNPACK. The ONNX Runtime 1.28.2 libraries of `sherpa_onnx_linux` and of `sherpa_onnx_android_arm64`,
`_armeabi` and `_x86_64` answer `XNNPACK execution provider is not supported in this build` (the
Linux one was run; the Android ones contain the same message and no `xnn_` kernel symbol, against 25
in the official `onnxruntime-android` 1.24.2 package). Using that package means replacing the
`libonnxruntime.so` that sherpa-onnx also loads, with a version we cannot test here. And the
translation models are 8-bit, whose integer matrix multiplications XNNPACK does not run; it would
help float operators (fp32 voices, convolutions), which we cannot measure without an ARM device.

Quantization. One tiny model (`opus-mt_tiny_eng-spa`) exported to float and quantized four ways, 150
FLEURS English sentences (`tool/bench/ort_bench.dart`, ONNX Runtime 1.28.2, 2 threads, x86), time per
sentence and chrF against the FLEURS Spanish (es_419) text:

| Variant | Mean | p90 | chrF | Size |
| --- | --- | --- | --- | --- |
| fp32 | 37.4 ms | 54.9 ms | 53.45 | 132 MB |
| **current** (uint8, per channel, reduce range) | 14.9 ms | 22.0 ms | 53.45 | 34 MB |
| int8, per channel | 14.6 ms | 21.3 ms | 53.63 | 34 MB |
| uint8, per tensor, reduce range | 13.1 ms | 19.0 ms | 53.35 | 34 MB |
| int8, per tensor | 12.7 ms | 18.5 ms | 53.66 | 34 MB |

The current models are already 2.5 times faster than float at the same chrF. The other variants
are 2 to 15 % faster and differ in chrF by less than the noise of 150 sentences (one decision to
the other is ±0.2); about a third of their texts differ from the float model's. A gain of 1 to 2 ms
per sentence does not justify exporting and hosting all the models again, with new pack ids, when
synthesis (about 0.04 of real time) is the larger part of a turn.

## Alternatives considered

- **Replace the ONNX Runtime library by the official Android package.** Not done: untestable
  here, a new Gradle artifact or a committed binary ([decision 0003](0003-minimal-dependencies-own-platform-code.md)),
  and a version different from the one sherpa-onnx was built against.
- **Export the models with int8 per tensor.** Not done, for the reason above. It may matter more on
  ARM, where signed and unsigned weights use different kernels.
- **fp16 voices.** Not tried: CPUs without native half-precision arithmetic convert on the fly.

## Consequences

- If a phone shows translation or synthesis too slow, the first thing to measure there is the same
  table (`tool/bench/ort_bench.dart` takes any pack folders) and then an ONNX Runtime build with XNNPACK.
- The binding is ready for it: a library with XNNPACK is used with `xnnpack: true` and nothing else
  changes. The test `asking for XNNPACK keeps the translation when it is missing` covers the fallback.
