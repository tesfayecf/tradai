# 0001: One context system: `AGENTS.md`, `_agents/`, `DEVELOP.md`, `ARCHITECTURE.md`

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

The repository started empty and is built largely by coding agents. Knowledge about why the app is
built the way it is must survive between sessions and tools.

## Decision

Import the context system of the owner's app template:

- `AGENTS.md` is the single, tool-agnostic entry point; `CLAUDE.md` only points to it.
- `_agents/` holds project memory, append-only decision records, workflows and the PRD archive.
- `DEVELOP.md` and `ARCHITECTURE.md` are the entry points for working on and understanding the app.
- PRDs are historical snapshots in `_agents/prds/`, never referenced from code or configuration.
- `.claude/` holds tool configuration only.
- `cmd/check-docs.mjs` (dependency-free Node) enforces links, PRD rules and the context index. It was
  adapted to scan Dart, Kotlin, Swift and Gradle files and to skip Flutter build folders.

## Rationale

Requested by the project owner on 2026-12-06 ("import the context management system" from the app
template).

## Alternatives considered

- **Knowledge under `.claude/`:** ties project knowledge to one tool.
- **A Dart docs test instead of the Node script:** would duplicate a working, dependency-free script;
  Node is already installed on the development machine.

## Consequences

- Every change that alters behavior, architecture or conventions updates `_agents/` in the same change.
- `node cmd/check-docs.mjs` is part of the quality gate.
