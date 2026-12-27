# 0008: Packs are downloaded in the app or imported from a folder

- **Status:** Accepted; what counts as installed is amended by 0015, how a download goes on by [0048](0048-downloads-that-check-themselves-and-go-on.md) and [0049](0049-downloads-go-on-in-the-background.md)
- **Date:** 2026-12-06

## Context

The brief asked for language packs downloaded on demand with WorkManager. The owner also asked for
an app that works with no internet connection, so packs must reach a phone that may never be online.

## Decision

- **Download in the app:** `PackStore` downloads with `dart:io` (resumable with HTTP range requests,
  sizes verified, archives extracted with bounded memory) while the packs screen is open.
- **Import from a folder:** packs prepared on a computer with `tool/fetch_packs.dart` are copied to
  the phone (USB file transfer) and imported with the Storage Access Framework folder picker
  (`PackImporter.kt`), which copies them into the app's packs folder, marker files last.
- A pack counts as installed only when its folder holds the `.installed` marker.

## Rationale

- Owner instructions: offline operation and minimal dependencies (WorkManager is an AndroidX library).
- Verified on an Android 15 emulator (2026-12-06): folders written by `adb push` into
  `Android/data/<package>/` are owned by the shell user and cannot be read by the app, so the only
  reliable offline route on Android 11+ is a copy made by the app itself from a folder the user picks.

## Alternatives considered

- **WorkManager:** keeps downloading in the background, but adds AndroidX; resumable downloads cover
  interruptions.
- **`adb push` into the app folder:** unreadable by the app on Android 11+.
- **`MANAGE_EXTERNAL_STORAGE`:** a broad permission for a narrow need, and restricted on Google Play.

## Consequences

- Downloads stop when the app is closed and resume when the packs screen is used again
  ([open questions](../memory/open-questions.md)).
- An import needs free space for a second copy of the packs while both exist.
