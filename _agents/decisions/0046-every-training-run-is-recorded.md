# 0046: Every training run is recorded in the repository, on fixed versions of its data

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

Since 2026-12-25 models are trained further on Kaggle ([decision 0038](0038-the-language-identifier-trained-further.md) and those after it). The decision
records and the notices of the releases say why, on what data and with what result, but not which run made a model or with which
settings: that was only in git-ignored folders of one machine and in a private Kaggle account. Several scripts ran before they were
committed, and all of them downloaded the latest version of their data. On 2026-12-27 the project owner asked how to "keep track of
them and know how they are being trained and with what data", and chose this record, its automatic writing and fixed versions.

## Decision

1. **`tool/kaggle.sh` records every run** in `tool/training/runs/RUN.json` when it pushes it and when it ends: the script and the commit that
   holds it (or a copy in `tool/training/scripts/`, if none does), the settings, the runs it builds on, how much data, the version of every
   source, the hours and the SHA-256 of the weights. What came of it is written by hand (`tool/training/runs.py note`).
2. **[`tool/training/README.md`](../../tool/training/README.md) is the log to read**, generated from those files. `tool/training/runs.py check` is part of the
   [quality gate](../workflows/run-the-quality-gate.md): it fails when the log is old or a training that ended does not say what came of it.
3. **A run downloads only what [`tool/training/sources.json`](../../tool/training/sources.json) names**, at the revision or with the checksum given there, with its licence. The
   helpers in `tool/training/kaggle_prelude.py` are put before every script; a source that is missing there, or a file that has changed, stops the run.
   Tatoeba offers only its current export: each run notes its checksum.

## Rationale

The request comes from the owner. The log's first 117 records were written afterwards from the scripts as they were pushed, which
`models/kaggle/*/kernel/` kept, and from the logs. Their Hugging Face versions are certain: on 2026-12-27 each repository's last change was older than the
first run. Of Tatoeba only the day is known.

## Alternatives considered

- **One table written by hand:** it would depend on somebody remembering, which is how the settings were left out so far.
- **One file for all runs:** two lanes end runs at the same time, and two branches would conflict in it.
- **An experiment tracker (MLflow, Weights & Biases):** a new dependency or a server ([decision 0003](0003-minimal-dependencies-own-platform-code.md)).

## Consequences

- Adding a source means reading its licence and writing it down first.
- To use a newer version of a data set, change its revision in `sources.json`: the change shows in the diff and in the records.
- **A run can be repeated, not reproduced to the bit:** the recognizers and translation models train until a clock ends them, and Kaggle's machine
  and some Python packages change.
- The full-precision weights, which a further training needs, are still only on the machine that ran it and on Kaggle
  ([open questions](../memory/open-questions.md)).
