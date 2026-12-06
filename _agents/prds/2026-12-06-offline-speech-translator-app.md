# Offline speech translator app

Written by the project owner on 2026-12-06 as the initial brief. Archived verbatim below; the
heading and this note are the only additions.

---

I'd build a **cascade pipeline**, voice detection → streaming speech recognition → translation → speech synthesis, using small specialist models rather than one big speech-to-speech model or an LLM. On a 4 GB phone your app gets only about 1–1.5 GB before Android starts killing it, so aim for about 500 MB of models loaded at once.

**Core runtime**

- **sherpa-onnx** (Apache-2.0) as the backbone. It bundles streaming and non-streaming ASR, TTS, spoken language ID and voice activity detection, with Kotlin and Java bindings. One native library means much less JNI work.

**Pipeline**

- **Voice detection:** Silero VAD (about 2 MB). It gates the mic and marks where each utterance ends.
- **Speech recognition:** use true streaming models, not Whisper as the main engine, because Whisper doesn't stream natively and is slow on budget CPUs.
  - Moonshine v2: its small streaming model (123M params) beats Whisper Small on English error rate, at about 73 ms latency versus 1.9 s, and it uses a separate model per language instead of one multilingual model.
  - For other languages, use sherpa-onnx's per-language streaming Zipformer models.
  - On 6 GB+ phones, add Nemotron 3.5 streaming as a premium tier: there's an int4 ONNX export, and one checkpoint covers 40 language-locales with automatic language detection.
- **Translation:** Bergamot (Firefox Translations) models via bergamot-translator. These are tiny int8 Marian models of a few tens of MB. Each model handles only one direction for one language pair, so you load two per conversation and pivot through English for missing pairs. An existing offline Android translator app already runs these Firefox models. Opus-MT on CTranslate2 can be the fallback.
- **Speech synthesis:** Piper-style VITS voices through sherpa-onnx (fast, about 60 MB per voice). Kokoro-82M (Apache-2.0) gives nicer voices on stronger phones. Android's system TTS is the last resort.

**App layer**

- Kotlin + Jetpack Compose, with Coroutines/Flow and a Channel between each stage.
- A microphone-type foreground service, recording 16 kHz mono with AudioRecord.
- Language packs downloaded on demand with WorkManager, not bundled in the APK.

**Conversation details that matter more than the models**

- **Half-duplex:** mute the mic while speech is playing, or the app will translate its own voice.
- **Latency:** show live captions as words are recognised, translate when the speaker pauses, and speak one sentence at a time. Target about 1–1.5 s from end of speech to translated audio.
- **Layout:** a split screen with one button per speaker is more reliable than automatic language detection.

**What I'd avoid at 4 GB**

- **LLM translators like HY-MT1.5-1.8B:** even at 4-bit it needs over 1 GB of storage and can be too slow for low-latency use. Also, its license territory is worldwide minus the EU, UK and South Korea.
- **NLLB and SeamlessM4T:** their licences are non-commercial.
- **Piper's licence, if your app is closed-source:** the maintained Piper repo is GPL-3.0, and so is the espeak-ng phonemizer it uses. That's fine for an open-source app.

**Worth studying before you start**

- **RTranslator**, an open-source offline Android conversation translator. Recent versions let users choose between Bergamot, Madlad 400 3B and HY-MT 1.5 1.8B for translation.
- **soniqo's speech-android SDK**, which runs low-memory streaming ASR for 25 European languages, plus TTS, VAD and noise cancellation, on ONNX Runtime. consider this app definition. Implement this. Take you own decisions. Do not ask questions. Plan with opus, code with sonnet, gather information and validate with haiku subagents. Do NOT ask questions. Do not stop until finished. do not make mistakes. Coss-platform mobile app (android and ios). No internet connectsion. Make you own assumptions. Search for open source tools and libraries. Do not make mistakes. Use subagens with smaller models to save usage.
