# 0004: Android first; iOS later

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

The development machine runs Linux. iOS builds need Xcode, which runs only on macOS.

## Decision

Build, test and ship Android first. Keep all Dart code platform-neutral and the platform contract
(`tradai/native`, `tradai/mic`) documented so an iOS implementation in Swift can be added later. The
`ios/` folder from `flutter create` stays in the repository but is not maintained yet.

## Rationale

The owner said "ignore ios build for now" (2026-12-06) after being told iOS cannot be built here.

## Alternatives considered

- **Write the Swift side now without compiling it:** untested code would rot or be wrong.

## Consequences

- The iOS side needs: `AVAudioEngine` capture at 16 kHz, playback, `AVAudioSession` `playAndRecord`,
  the same channel contract, and `NSMicrophoneUsageDescription`. Tracked in
  [open questions](../memory/open-questions.md).
