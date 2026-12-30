# 0059: Models are loaded before the first tap, and the other person's recognizer before their turn

- **Status:** Accepted
- **Date:** 2026-12-30

## Context

Every model was loaded when something first needed it. The first tap on the microphone waited for the
listen isolate, the detector and a recognizer, and the first change of speaker for the other recognizer.
On the development machine `tool/bench/first_tap.dart` waited seconds for single models
([open questions](../memory/open-questions.md), "Models tidied once would load in about half the time").
Nothing is measured on a phone.

## Decision

`ConversationController.loadModelsAhead`, which the app calls when its services are ready:

- When nothing has changed for a second and the conversation is idle, it loads the engines, the
  recognizer of the person at the bottom, the translation from their language and the voice that reads
  it. Packs arriving and settings changing start the second again. Not in the automatic mode or with a
  linked phone.
- When the app begins to speak a translation, and the microphone is therefore off, the listen isolate
  loads the recognizer of the person who answers (`ListenWorker.loadAhead`), only if it fits in the
  cache beside the current one. Not with headphones, where the microphone stays on.
- A failure is only logged. The tap that needs the model tries again and says what is wrong.

## Rationale

The brief of 27 December 2026 asks for the time to a ready microphone and to the first spoken word to
be improved where a measurement shows it. A load is processor time that can be spent while nobody waits.
Only the first speaker's side is loaded while idle because a tap during a load has to wait for its end.
The other recognizer waits for playback because audio waits while the listen isolate loads, and the
memory plan of [decision 0032](0032-nvidia-fastconformer-replaces-kroko.md) still holds: nothing is
loaded that would evict the recognizer in use.

## Alternatives considered

- **Load both directions when the app opens:** a first tap would have longer to wait, and on 4 GB the two
  directions need not fit together.

## Consequences

- An app that is opened and not used holds the models of one direction in memory. Unloading them when memory
  runs low is decision 0051, of the sturdiness stream.
- A tap within the load, about a second after the app opens, waits for what is left of it.
- When the two recognizers do not fit together, the change of speaker waits as before.
- Not tried on a phone: the times, the memory and the warmth of the phone are unknown.
