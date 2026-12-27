# 0052: The phonemizer's data is copied by our own code, behind the first screen

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

espeak-ng reads its data from files, so the first start of the app copies 355 files (18 MB) out of the
app's assets. `extractEspeakNgData` of `piper_phonemize` did this, and `AppServices.create` waited for it
before the first screen. The function creates the folder, then writes the files, ignores a file it cannot
write, and skips everything when the folder exists. Reproduced on the development machine: with half of
the files missing, as after a start that Android ended in the middle, the next start left 178 of 355
files, and so would every later one. The copy took 0.7 s there; the time on a phone is not measured.

## Decision

- `EspeakData` (`lib/core/storage/espeak_data.dart`) copies the assets to `espeak-partial`, flushes each
  file, and renames the folder to `espeak-<version of the package>` when all of them are written. A folder
  with that name is complete. A failure is thrown, and the next request tries again.
- The app starts the copy when it starts and does not wait for it: the engine that speaks does.
- The folder that the package's function left, complete or not, is replaced once.
- The version is a constant that a test compares with `pubspec.lock`.

## Rationale

The first screen does not need the data, and a voice cannot work with half of it. The rename is how the
packs are already installed ([lessons learned](../memory/lessons-learned.md), "A pack can be complete in
size and wrong in content"). The version in the name brings new data with a new version of the package;
the old function would have kept the old data.

## Alternatives considered

- **Keep the package's function and delete an unmarked folder first:** it hides failed writes, so a full
  storage would still count as complete.
- **Copy only the dictionaries of the app's ten languages:** less to write, but which files espeak-ng
  opens for a voice was not verified. Not needed once nobody waits for the copy.

## Consequences

- A phone that updates the app copies the data once more; a conversation started within that time waits
  for the voice.
- Upgrading `piper_phonemize` needs the constant changed; the test fails until then.
- Not tried on a phone.
