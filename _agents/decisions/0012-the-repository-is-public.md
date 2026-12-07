# 0012: The repository is public

- **Status:** Accepted
- **Date:** 2026-12-07

## Context

[Decision 0010](0010-offline-recognizer-and-own-opus-mt-exports.md) hosts our four Catalan and
Slovak Opus-MT exports as assets of the release `models-1` of this repository. The repository was
private. GitHub serves a private repository's release assets only to signed-in users, and the app
downloads packs without any login. On 2026-12-07 the project owner reported that, on their phone,
the Catalan and Slovak translation packs could not be downloaded while every other pack could. An
anonymous request for one of those assets returned HTTP 404. The other packs come from public
sources (sherpa-onnx releases, Hugging Face).

## Decision

`tesfayecf/tradai` is public, by the project owner's instruction ("make the repo public",
2026-12-07). The exports stay where decision 0010 put them. The catalog and every build already
released (0.1.0, 0.1.1) download from there, so no new build is needed.

## Rationale

The project owner decided it. It also suits the licence: the app is GPL-3.0-or-later
([decision 0007](0007-piper-voices-and-gpl-licence.md)).

Before the change, the whole git history was checked for secrets (key stores, key files,
environment files, tokens, private keys); none were found. Commit author emails are visible in a
public repository.

## Alternatives considered

- **A separate public repository for the model files only:** proposed by the agent so that the
  code could stay private. The owner rejected it ("do not create a separate repository").
- **Importing the packs from a folder:** remains available offline, but it is not a fix for the
  in-app download.

## Consequences

- The repository must stay public, or the Catalan and Slovak translation packs cannot be
  downloaded in the app.
- Releases (APKs and `models-1`) are public downloads.
