# 0002: Flutter for one Android and iOS code base

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

The brief named Kotlin + Jetpack Compose, which is Android only, but the owner also asked for a
cross-platform mobile app for Android and iOS.

## Decision

Build the app in Flutter (Dart 3.14, Flutter 3.50.2). Platform code (audio, foreground service,
permissions) is written by us in Kotlin (and later Swift) behind one method channel and one event
channel. The brief's "Channel between each stage" becomes one isolate per heavy stage, connected by
`SendPort` messages.

## Rationale

The owner asked for Android and iOS. sherpa-onnx, the runtime named in the brief, publishes an
official Flutter plugin (`sherpa_onnx`, Android and iOS) with streaming ASR, VAD and TTS, so one Dart
code base can drive the whole pipeline.

## Alternatives considered

- **Kotlin + Compose, then a separate Swift app:** two code bases for one product.
- **Kotlin Multiplatform with Compose Multiplatform:** sherpa-onnx has no KMP bindings for iOS; we
  would write the iOS interop ourselves.
- **React Native:** sherpa-onnx has no maintained React Native package.

## Consequences

- Heavy inference runs in background isolates to keep the UI smooth.
- Platform features need our own Kotlin/Swift code ([decision 0003](0003-minimal-dependencies-own-platform-code.md)).
