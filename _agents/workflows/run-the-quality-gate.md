# Workflow: run the local quality gate

The gate before every commit. Toolchain paths are in [`DEVELOP.md`](../../DEVELOP.md#toolchain).

1. `dart format --output=none --set-exit-if-changed lib test` prints nothing to change.
2. `flutter analyze` reports no issues.
3. `flutter test` passes. Model tests are skipped unless `TRADAI_ORT_LIB`, `TRADAI_MT_ROOT` and
   `TRADAI_SHERPA_LIB` / `TRADAI_PACKS_ROOT` are set; run them with the variables set when you touch
   `lib/core/ort/`, `lib/pipeline/` or `lib/catalog/` ([`DEVELOP.md`](../../DEVELOP.md#model-tests)).
4. `node cmd/check-docs.mjs` prints `check-docs: ok`.
5. `flutter build apk --release --split-per-abi` succeeds when `android/` or dependencies changed.
6. If anything fails, fix the **cause**, not the test, and re-run until green.
