# Project context

Current as of 2026-12-06. Read this for the "why" and the boundaries of the app. For how it is built
see [`ARCHITECTURE.md`](../../ARCHITECTURE.md); for setup see the root [`README.md`](../../README.md).

## What Tradai is

An offline conversation translator for two people sharing one phone. Each person has half of the
screen and a button; what one says is recognized, translated and spoken aloud in the other's
language. All models run on the phone; language packs are downloaded once (or imported from a folder copied to the phone) and
the app then works without any network. Two people can also link their own phones over a shared
Wi-Fi network or a hotspot, with no server: each phone listens to its own person, and each person
hears the other in headphones in their own language
([decision 0020](../decisions/0020-two-phones-linked-on-the-local-network.md)). In the automatic mode the
phone finds out which of up to three languages is spoken and translates it into the one chosen for it
([decision 0037](../decisions/0037-an-automatic-mode-that-finds-out-the-language.md)).

## Users

- **Two people without a common language**, face to face, often where there is no data connection
  (travel, fieldwork). The phone may be a budget Android phone with 4 GB of RAM.
- **The owner**: a software engineer who builds the app with coding agents and wants to own the code.

## Status

- First version, Android only. Languages: English, Spanish, Catalan and Slovak, which must work
  reliably, plus French, German, Italian, Dutch, Russian and Ukrainian, which are nice to have
  ([decision 0033](../decisions/0033-italian-dutch-russian-and-ukrainian.md): Dutch
  recognizes less accurately). Every translation model is our own Opus-MT export; Catalan uses an offline recognizer
  ([decision 0016](../decisions/0016-a-faster-recognizer-for-catalan.md)), Slovak, Russian and Ukrainian
  TinyASR ([decision 0060](../decisions/0060-tinyasr-recognizes-ukrainian-russian-and-slovak.md)).
  English uses the offline Parakeet ([decision 0017](../decisions/0017-quality-pass-recognizers-voices-and-memory-plan.md)). Catalan text is punctuated by a small model
  ([decision 0018](../decisions/0018-punctuation-for-catalan.md)). The voices are those whose whole licence chain allows commercial use
  ([decision 0026](../decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md)). Chinese was
  dropped ([decision 0013](../decisions/0013-chinese-and-russian-are-no-longer-offered.md));
  Russian came back with a tiny single-target model (decision 0033).
- Tested on the development machine, on an Android emulator and, by the owner, on a 4 GB phone,
  where it works correctly (2026-12-14); nothing was measured on the phone, see
  [open questions](open-questions.md). Linking two phones is tested on the development machine
  only.

## Non-goals

- A single speech-to-speech model or an LLM translator (memory and latency on 4 GB phones).
- Cloud fallback of any kind, and any server between two linked phones.
- Models with non-commercial licences (NLLB, SeamlessM4T).
