# Workflow: run the local quality gate

The gate before every commit. Run it in a shell where `. tool/env.sh` was sourced, so only the
project's `.sdk/` toolchain is used ([`DEVELOP.md`](../../DEVELOP.md#toolchain)).

1. `dart format --output=none --set-exit-if-changed lib test tool integration_test` prints nothing to change.
2. `flutter analyze` reports no issues.
3. `flutter test` passes. Model tests are skipped without real models; run
   `tool/model_tests.sh <packs-dir>` when you touch `lib/core/ort/`, `lib/pipeline/` or
   `lib/catalog/` ([`DEVELOP.md`](../../DEVELOP.md#model-tests)).
4. `node cmd/check-docs.mjs` prints `check-docs: ok`, and `tool/training/runs.py check` prints `training runs: ok`.
5. `flutter build apk --release --split-per-abi` succeeds when `android/` or dependencies changed.
6. If anything fails, fix the **cause**, not the test, and re-run until green.
