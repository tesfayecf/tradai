# Conventions in practice

Current as of 2026-12-06. Commands are in [`DEVELOP.md`](../../DEVELOP.md).

## Dart

- Dart 3.14 / Flutter 3.50.2, `flutter_lints`, `dart format` (80 columns).
- State with `ChangeNotifier` and `ListenableBuilder`; no state-management package
  ([decision 0003](../decisions/0003-minimal-dependencies-own-platform-code.md)).
- Heavy work (models) never runs on the main isolate. Isolate messages are plain Dart objects of
  classes defined next to the worker.
- Native memory from `package:ffi` is freed in `finally` blocks; every model wrapper has `dispose()`.
- Paths inside a pack are relative to the pack folder and come only from `lib/catalog/catalog.dart`.

## Kotlin

- Android framework APIs only, no AndroidX or other Gradle dependencies.
- Platform calls reply on the main thread; audio runs on its own threads.

## Tests

- Pure logic is tested without models. Tests that need models or native libraries read their
  locations from environment variables and are skipped when they are unset.
- Translation tests assert the exact token ids and text that Hugging Face's `MarianTokenizer` and a
  Python ONNX Runtime greedy decode produce.

## Git and documentation

- Main branch `master`; branches `<type>/<short-description>`; conventional commits.
- One home per fact; update `_agents/` in the same change that makes it stale.
