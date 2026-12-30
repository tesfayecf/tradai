# 0050: The conversation holds the phone's sound, and waits for calls and alarms

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

The app never asked Android for audio focus. A phone call, an alarm, a navigation voice or music collided with a conversation: both
sounded at once, the microphone wrote down the other voice, and during a call Android gives every other app silence instead of the
microphone ([sharing audio input](https://developer.android.com/media/platform/sharing-audio-input)), so the app "listened" to nothing.
The brief of the app work (2026-12-27) asks to pause and to continue when it is over.

## Decision

- **Focus is held while the conversation listens or speaks**, and given back when neither goes on (`SoundFocus`, `AudioFocus.kt`). The
  request is `AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE`, accepts a delayed grant, and pauses instead of ducking.
- **A loss for a while** (call, alarm, navigation): `ConversationController.interrupted` is true. The words so far are finalized and
  translated, the microphone is given back, the clip that plays is cut off and played again from its start afterwards. The side that
  listened listens again by itself. The same holds linked (the partner's phone goes on; what they say waits, ten turns at most) and in the
  automatic mode.
- **A loss for good** (music, a video): the conversation stops with the problem `ProblemKind.interrupted`. Translations in progress are
  shown, not spoken; they can be replayed. A tap takes the sound back.
- **A tap while it waits** asks again: that takes the sound from an alarm, never from a call; then the tap stops listening.
- **The capture service keeps running during a pause** (`pauseCapture`), as the microphone may not be started again from the background.
- **A phone that refuses focus outside a call is no reason not to talk**: the conversation goes on without it.

## Rationale

- Android documents the exclusive transient gain for "audio recording or speech recognition", when no notification should sound meanwhile,
  and the transient one for when the user expects what played before to resume
  ([AudioFocusRequest](https://developer.android.com/reference/android/media/AudioFocusRequest)).
- The same page: focus is locked during a call, and a request that accepts a delayed grant is told when the call ends. Speech is not ducked
  automatically; the app has to pause.
- An app that targets Android 14 or later gets a `SecurityException` when it creates a microphone service in the background
  ([restrictions](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)), and the person is in the
  phone app when a call ends.
- Playing the cut sentence again, the limit of ten turns (as many as can be replayed) and what a tap does are the implementing agent's
  design, not tried with users.

## Alternatives considered

- **`AUDIOFOCUS_GAIN`:** the music that played before would not resume; it is for playback of unknown length.
- **Focus only while a translation plays:** music would come back between the sentences, into the microphone.
- **Ducking:** two voices at once, and the microphone hears the other one.
- **Watching for a silenced recorder** (`isClientSilenced`): it would notice an app that takes the microphone without asking for focus. Not
  built; see [open questions](../memory/open-questions.md).

## Consequences

- `AudioPort` has `requestFocus`, `abandonFocus`, `focusChanges` and `pauseCapture`; iOS will need the interruptions of `AVAudioSession`.
- The behaviour is tested with a simulated phone (`test/conversation/sturdiness_test.dart`, `random_events_test.dart`). Nothing of it was
  tried on a phone when this was written.
