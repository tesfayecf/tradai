# 0027: Licences of the models and native libraries, audited, and what the licences page shows

- **Status:** Accepted; the two open items about native-library notices are closed by 0028, the training-data question by 0031, and Kroko is replaced by 0032
- **Date:** 2026-12-12

## Context

[Decision 0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md) audited the voices.
The owner asked to finish the audit for everything else the app ships or downloads, and to show the
attributions in the app (2026-12-12). Each model card was read on 2026-12-12 on Hugging Face (the
pinned revision where the catalog pins one); the native libraries were read from the pub cache.

| Component | Licence and where it is stated | Training data the card names | Finding |
| --- | --- | --- | --- |
| `vad-silero-v5` | MIT, Silero Team (`snakers4/silero-vad` `LICENSE`) | — | Allowed; the copyright line was not shown |
| `asr-en-2` Parakeet TDT-CTC 110M | CC BY 4.0 (`nvidia/parakeet-tdt_ctc-110m`; sherpa-onnx's export script names it) | 36,000 h of English from NeMo and Suno | Allowed |
| `asr-es`, `asr-fr`, `asr-de` Kroko 2025-08-06 | None granted. `Banafo/Kroko-ASR`'s `LICENSE` is empty and its licence name is "test". When sherpa-onnx uploaded these archives (2025-08-16) the card said "still under consideration (likely Coqui) … Free for non-commercial use"; on 2025-09-24 it said the new `.data` models "are CC-BY-SA licensed, the .onnx are still non-commercial only". The archives hold `.onnx` files | Not stated | **Not licensed for commercial use**, against the non-goal in [project context](../memory/project-context.md) |
| `asr-sk` neurlang Zipformer2 | CC BY 4.0; base `Zengwei/icefall-asr-librispeech-streaming-zipformer-2023-05-17`, Apache-2.0 | SloPalSpeech and trepal (CC BY 4.0), FLEURS (CC BY 4.0), Common Voice 27.0 and Lili (Mozilla Data Collective, not checked), TEDxSK ("Creative Commons 3.0", variant not given), Greenie audiobooks "scraped 2026-11-11" (no licence stated) | Model allowed; two data sources unclear |
| `asr-nemotron-3.5-streaming` | OpenMDW-1.1 (`nvidia/nemotron-3.5-asr-streaming-0.6b`): permissive, no use restrictions or share-alike; a distributor keeps a copy of the agreement and the notices; rights end for whoever sues claiming the model infringes a patent or copyright | NVIDIA's proprietary Riva set, Granary, MLS, Common Voice, FLEURS, VoxPopuli; some labels from other models | Allowed |
| `asr-ca` | CC BY 4.0 (`projecte-aina/stt_ca-es_conformer_transducer_large`), base `nvidia/stt_es_conformer_transducer_large` CC BY 4.0 | 7,426 h Catalan and Spanish, including non-anonymized parliament recordings | Allowed |
| `punct-romance` | Apache-2.0 (`1-800-BAD-CODE/punctuation_fullstop_truecase_romance`) | StatMT News Crawl; Catalan from OpenSubtitles | Allowed |
| Opus-MT, 13 directions | Apache-2.0; `opus-mt-en-de` CC BY 4.0 (each `Helsinki-NLP` card, including the six `opus-mt_tiny_*`); the Xenova exports state no licence of their own | OPUS corpora (the tiny models largely subtitles) | Allowed |
| Voices | [Decision 0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md) | | Allowed |
| `sherpa_onnx` 2.0.3 | Apache-2.0. It no longer links espeak-ng: its build has no espeak-ng or piper-phonemize module, and the library itself prints "espeak-ng is no longer used" | | Allowed |
| ONNX Runtime 1.28.2 (`libonnxruntime.so`, shipped by `sherpa_onnx_android_*`) | MIT, Microsoft Corporation | | Allowed; its notice was missing from the licences page, because `sherpa_onnx`'s `LICENSE` holds only Apache-2.0 |
| `piper_phonemize` 1.6.1 with `espeak-ng-data` | GPL-3.0 | | The only GPL component: the reason the app is GPL ([decision 0007](0007-piper-voices-and-gpl-licence.md)) |
| Other Dart packages | BSD, MIT or Apache-2.0 (`LICENSE` of each) | | Allowed; Flutter puts them on the licences page |
| Android | No Gradle dependency | | — |

Licences page before this decision: the pack titles with their licence strings, the Dart packages,
and a line saying Tradai is GPL-3.0-or-later. Three things were missing:

- **Where each model comes from:** no link to its card. CC BY requires a link to the licence and
  credit to the creator, and asks for a link to the work.
- **The ONNX Runtime notice:** MIT requires it in every copy.
- **Where to get the source:** GPL-3.0 section 6 requires access to the corresponding source of
  the binary.

## Decision

- **A source link for every pack:** each pack names the page its licence comes from, its model
  card or repository (`ModelPack.source`). The licences page shows it after the licence text, and a
  test requires a link for every pack.
- **Precise licence strings:** they name the creator, the licence and what this project changed,
  and give the Silero copyright line. The Kroko strings say they were offered for non-commercial
  use only and that no licence was published.
- **Two new licences-page entries:**
  - The ONNX Runtime MIT notice.
  - The address of the source code of every released version: the repository's releases page,
    where each tag holds the source of its build.
- **Kroko is not replaced in this change:** swapping a recognizer needs word-error and timing
  measurements. Spanish, French and German recognition is a blocker for any monetization and
  already conflicts with the non-goal; see [open questions](../memory/open-questions.md).
- **Training data is recorded, not judged:** this audit records the data each card names. Whether
  a dataset's terms bind a model published under its own licence is not settled here. Piper is
  different: its own licensing page ties a voice to its datasets. That question is the owner's
  (open questions).

## Rationale

- **The owner's request:** finish the audit and show the attributions, before deciding how to
  monetize (2026-12-12).
- **Requirements of the licences:**
  - **CC BY 4.0, section 3(a):** credit the creator, keep the notice, link the licence and say
    what was modified.
  - **MIT:** keep the copyright and permission notice in every copy.
  - **OpenMDW-1.1:** keep a copy of the agreement and the notices when distributing.
  - **GPL-3.0, section 6(d):** the source may be offered from a network server next to the binary.
- **Why link the releases page:** a link to the repository's releases page serves every version,
  without a version constant in Dart.

## Alternatives considered

- **Full licence texts of every model licence in the app (CC BY, CC BY-SA, Apache-2.0,
  OpenMDW):** rejected for now. The packs are downloaded from their publishers, not shipped in the
  app. CC BY accepts a link to the licence, and Apache-2.0's text is already on the page (the
  `sherpa_onnx` entry). A version of the app that bundles models must revisit this.
- **Replacing Kroko now:** deferred, because it needs measurements first. Candidates with a stated
  commercial licence are listed in open questions.
- **Opening links in a browser:** this needs Kotlin code or a dependency
  ([decision 0003](0003-minimal-dependencies-own-platform-code.md)). The page shows the addresses as
  text instead.

## Consequences

- The licences page credits every model with a link, shows the ONNX Runtime notice, and says
  where the source is.
- **Spanish, French and German use recognizers that are not licensed for commercial use.**
  Monetizing in any form waits until they are replaced.
- **Still open** (in open questions):
  - **Our own releases carry no licence file:** `models-2`, `asr-1` and `punct-1` state their
    licence only in the release notes; Apache-2.0 asks a redistributor to give the licence text.
  - **sherpa-onnx's bundled code was not checked one by one:** the third-party code it links
    statically (Kaldi feature and decoder code, OpenFst and others).
  - **ONNX Runtime's `ThirdPartyNotices`** is not shown.
