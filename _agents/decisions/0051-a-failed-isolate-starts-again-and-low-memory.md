# 0051: A failed isolate starts again by itself, and unused models go when memory is low

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

The models run in two isolates (listen and speak). An error nobody catches ends an isolate. Until now the app did not notice when it was
the listen isolate: the screen said "listening" for ever, and the next tap prepared for ever, waiting for an answer from an isolate that was
gone. When it was the speak isolate, every turn in flight failed. A worker whose native library did not load never failed to start, and one
that nobody listened to never finished ending: `StreamController.close()` completes only when somebody listens. And when a phone ran out of
memory, Android ended the app; nothing gave memory back. The brief of the app work (2026-12-27) asks to restart a failed isolate once, to
keep the conversation, to tell the person only when that fails too, and to unload what is not in use.

## Decision

- **The listen isolate** is started again and listens to the same side. The words that were on screen as a caption count as said. When the new
  one dies before it understood anything, listening ends with `ProblemKind.listening`; a tap tries again.
- **The speak isolate** is started again and gets every turn that was in flight, each from the first sentence that was not finished
  (`SpeakRequest.firstSentence`). The oldest of them is suspected of the crash: a turn that ends two isolates fails, alone.
- **An isolate that dies frees its models first**: they are native memory, which outlives the isolate. A recognizer that fails three times
  without finishing an utterance ends its isolate on purpose.
- **A worker answers everybody**: requests to an isolate that is gone fail at once (`WorkerReplies`). A new engine waits for the end of the
  one before, ten seconds at most (`EngineSlot`).
- **Low memory** frees every recognizer, translator and voice that the current side does not use, and all of them when nobody listens
  (`ModelCache.trim`). The budgets of [0032](0032-nvidia-fastconformer-replaces-kroko.md) and
  [0035](0035-quality-over-speed-for-recognizers-and-translation.md) stay: the next change of speaker loads what it needs.
- **Who says that memory is low** (`MemoryWatch.kt`): `onTrimMemory` with `RUNNING_LOW`, `RUNNING_CRITICAL` or `BACKGROUND` and above. On
  Android 14 to 17 the app asks `ActivityManager.MemoryInfo.lowMemory` every 15 s while the microphone is on.

## Rationale

- One restart, silence about it and no endless loop are what the brief asks for. That an engine must have understood something before it may
  be restarted again makes a model that crashes every time stop after two tries, while a rare crash never ends a conversation.
- Android does not send the `RUNNING` levels to apps from API 34 to 37, and repurposes them from 38
  ([ComponentCallbacks2](https://developer.android.com/reference/android/content/ComponentCallbacks2)), so on most phones of today a
  conversation on screen would hear nothing. Flutter's `didHaveMemoryPressure` was not used: it does not tell the levels apart, and with
  `UI_HIDDEN` models would go every time somebody looks at another app.
- The three failures and the 15 s are choices of the implementing agent, not measurements.

## Alternatives considered

- **Restarting without a limit, or after a growing pause:** a damaged pack would keep loading and crashing, with the microphone on.
- **Smaller budgets for the rest of the session after a warning:** when memory stays low the warning repeats and frees again, so the effect is
  the same without a second plan.
- **Noticing an isolate that hangs:** not built; nothing tells a slow phone from a stuck one. See
  [open questions](../memory/open-questions.md).

## Consequences

- After a warning the first turn of the other side loads its recognizer, as pairs that do not fit always do.
- A native crash still ends the whole app: only errors of Dart code end an isolate alone.
- Tested with a simulated phone (`test/conversation/sturdiness_test.dart`, `random_events_test.dart`) and
  `test/pipeline/worker_lifecycle_test.dart`, not on a phone.
