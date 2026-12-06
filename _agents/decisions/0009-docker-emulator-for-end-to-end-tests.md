# 0009: End-to-end tests run on an Android emulator in Docker

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

The owner asked for an emulator test environment in Docker and for end-to-end tests of the app on
it. Unit and model tests run on the computer; nothing checked the installed app with its
microphone, speaker and pack import together.

## Decision

- `tool/emulator/` builds an image (Ubuntu 24.04, pinned command-line tools, the Android 35
  google_apis x86_64 system image) that runs one headless emulator with KVM. Its AVD lives in a
  Docker volume, and its adb port is published on `127.0.0.1:15555` only.
- Audio goes through the emulator's gRPC API (`injectAudio`, `streamAudio`), used from inside the
  container by `audio.py` with stubs generated from the emulator's own proto. gRPC is not published.
- `tool/emulator.sh` drives the container; `tool/e2e/run.sh` is the end-to-end test: install the
  release APK, import packs through the folder picker, speak into the microphone, check captions,
  translation and that the translation is played, for en↔es and ca↔sk. Speech fixtures are
  synthesized with the app's own voices (`tool/e2e/speech_fixtures_test.dart`).
- The emulator, Docker and the gRPC Python packages are development tools only; the app's
  dependencies ([decision 0003](0003-minimal-dependencies-own-platform-code.md)) do not change.

## Rationale

- Owner request.
- Verified 2026-12-06: the emulator's built-in PulseAudio client never connected to a PulseAudio
  server in the container (`Failed to initialize PA context`, no connection on the server), whatever
  the socket path, runtime directory or anonymous authentication; the gRPC audio API works with
  `-audio none`.

## Alternatives considered

- **PulseAudio null sinks as microphone and speaker:** failed as described above.
- **A published image (budtmo/docker-android and similar):** a third party's image and scripts; our
  Dockerfile is about 50 lines and pins what it installs.
- **Flutter integration tests only:** they cannot drive the system folder picker or feed the
  microphone; `integration_test/` still runs on the emulator as an optional last step.

## Consequences

- The image is about 6 GB and the first build downloads about 2 GB; it needs KVM, so it does not
  run on macOS or in CI without nested virtualization.
- UI steps find elements by their accessibility labels (`content-desc`), so labels must stay
  meaningful; the packs button got one for this.
- The speaker stream is quiet (speech around -40 dBFS at any media volume), so the spoken check
  counts 100 ms windows above a low floor ([open questions](../memory/open-questions.md)).
