# 0011: Hands-free turn-taking, and one button that does what the moment needs

- **Status:** Accepted
- **Date:** 2026-12-06

## Context

The project owner asked for the voice detection and response workflow to be "very refined, easy to
use, intuitive and robust", because that is where apps like this usually fail. Until now every
turn needed a tap: each person tapped their button to talk, the app ended the utterance after
0.6 s of silence, and nothing told the next person it was their turn. Several failures were also
silent:

- a model that did not load showed a snackbar for a few seconds and the button went back to
  "Tap to speak";
- speech that produced no text vanished without a word;
- noise that produced one stray letter was translated and spoken.

## Decision

- **Hands-free turn-taking, on by default.** When the translation of what the listening side said
  has been spoken, the other side starts listening by itself. The phone vibrates briefly and the
  hint says "Your turn: speak now" in that person's language. A conversation then needs one tap
  to start. Settings → Hands-free turn-taking turns it off.
- **One button, its action follows the moment** (`ConversationController.tap`):
  - while the app speaks, a tap stops it and listens to that side (interrupting);
  - while the person is talking, a tap ends the utterance now instead of waiting for the pause;
  - otherwise it starts or stops listening.
- **Pause length is a setting:** short 0.5 s, normal 0.8 s (the default, was 0.6 s), long 1.3 s.
  It is the Silero `minSilenceDuration`; a change recreates the listen engine.
- **Visible state:**
  - a ring around the button follows the microphone level;
  - the active half has a coloured frame;
  - the caption shows "…" as soon as a voice is detected, before the first word;
  - hints are in each person's language and read out by screen readers (live region).
- **No silent failures:**
  - a start failure is kept as a `ConversationProblem` and shown as a card in both halves, with the
    fix (open the language packs, or try again), until the next successful start;
  - speech of 0.9 s or more that gives no text shows "Didn't catch that";
  - finals with fewer than two letters (one Han or kana character is enough) are dropped as noise.
- **Replay:** the person a translation was for can play it again; the audio of the last 10 turns is
  kept.

## Rationale

The goal is the project owner's (see Context). The specific choices are the implementing agent's
design reasoning and have not been tried with real users:

- Two people facing each other naturally alternate. Re-tapping after every answer is the step most
  likely to be forgotten, and one person speaking into a side that is not listening loses that
  turn.
- Interrupting must be possible without finding a separate control; the button that is already
  under the person's thumb is the obvious place.
- 0.6 s of silence cut sentences in two when someone hesitated. People differ, so it is a setting.

The thresholds (0.9 s, two letters, the pause lengths) are untested guesses; see
[open questions](../memory/open-questions.md).

## Alternatives considered

- **Full-duplex automatic language detection** (both sides always listening): no language
  identification model in the packs, and the half-duplex rule exists so the app never hears
  itself ([ARCHITECTURE.md](../../ARCHITECTURE.md), conversation rules).
- **Hold to talk:** precise, but it needs a hand on the phone for every sentence and does not fit
  the phone lying on a table between two people.
- **A separate stop or interrupt button:** more controls on a half screen that is read upside down
  by the other person.

## Consequences

- The e2e test checks the hand-over after every turn.
- Errors from starting are no longer snackbars; `lastError` is for failures during a conversation
  (translation, synthesis, playback).
- A second listen-engine option (`ListenOptions.pauseSeconds`) recreates the listen isolate when it
  changes, like the recognizer family.
- Accessibility labels of the button are still in English (the e2e test finds the button by them).
