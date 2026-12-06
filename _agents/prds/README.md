# PRDs: the historical requirements archive

A PRD (product requirement document) is a point-in-time statement of what the owner wanted when it
was written. PRDs are **historical records**. They are not a description of the current system, and
PRDs written at different times **may contradict each other**: a later one can remove, rename or
replace what an earlier one asked for.

To find out how the project behaves today, use the sources in this order: the running application
and its tests, then [`ARCHITECTURE.md`](../../ARCHITECTURE.md) and
[`_agents/decisions/`](../decisions/README.md), then [`_agents/memory/`](../memory/). Read a PRD only
to understand the intent behind a past change.

## Rules

- All PRDs live in this folder, in one flat folder with no subfolders.
- A merged PRD is immutable. Only typographical and formatting corrections are allowed.
- When new requirements change or contradict an earlier PRD, write a **new** PRD. Leave the earlier
  one untouched and update its status in the table below.
- The status of a PRD is recorded **only in this index**, never inside the PRD file.
- No code, test, script, build, environment or configuration file, comment or docstring may
  reference a PRD or a requirement identifier taken from one. Describe the behavior and the reason
  where they are needed, and record significant rationale in
  [`_agents/decisions/`](../decisions/README.md).

## Naming convention

```
YYYY-MM-DD-<description>.md
```

- **Date**: the ISO 8601 date on which the PRD was written.
- **Description**: exactly 3 to 5 words that name the subject, lowercase, joined by hyphens.
- Name the subject, not the document type: never "prd", "requirements", "spec" or "document".
- A plain alphabetical listing of this folder must equal chronological order.

## Index

In chronological order.

| File | Date | Title | Status |
| --- | --- | --- | --- |
| [2026-12-06-offline-speech-translator-app.md](2026-12-06-offline-speech-translator-app.md) | 2026-12-06 | Initial brief: offline cascade speech translator | Partly superseded: Flutter instead of Kotlin + Compose (decision 0002), Opus-MT instead of Bergamot (0006), no Moonshine (0005) |
| [2026-12-06-scope-minimal-dependencies-android-first.md](2026-12-06-scope-minimal-dependencies-android-first.md) | 2026-12-06 | Minimal dependencies, Android first, import the context system | Current |
