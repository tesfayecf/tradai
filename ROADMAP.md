# Roadmap to monetization

What has to happen before Tradai can earn money on Google Play, ordered by priority first and then by
effort. Effort is a rough estimate: S (hours), M (days), L (weeks), XL (months).

Tick a step (`[x]`) in the same change that completes it, and note the date and the pull request or
release. Details belong in the linked decision records and in
[`open-questions.md`](_agents/memory/open-questions.md); this file only tracks the order and the state.

## Steps

- [x] **0. Decide the revenue model** (Blocker, S). Done 2026-12-14: a price on Google Play, with
  ads perhaps later ([decision 0034](_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
- [x] **1. Upload the `voices-1` release and merge the voice fix** (Blocker, S). Done 2026-12-11:
  release [`voices-1`](https://github.com/tesfayecf/tradai/releases/tag/voices-1),
  [PR #11](https://github.com/tesfayecf/tradai/pull/11),
  [decision 0026](_agents/decisions/0026-voices-whose-whole-licence-chain-allows-commercial-use.md).
- [x] **2. Finish the licence audit** of the recognizers, Silero, Nemotron, the translation models and
  the native libraries (Blocker, S–M). Done 2026-12-12:
  [decision 0027](_agents/decisions/0027-licences-of-the-models-and-native-libraries.md),
  [PR #12](https://github.com/tesfayecf/tradai/pull/12).
- [x] **3. Attributions and the source code in the app** (Blocker, S): every pack's licence and source
  page, the licence texts, the ONNX Runtime notice and the source code address on the licences page.
  Done 2026-12-12: [PR #12](https://github.com/tesfayecf/tradai/pull/12).
- [x] **3a. Replace the Kroko recognizers** for Spanish, French and German (Blocker, M–L). They were
  offered for non-commercial use only and no licence had been published for them. Done 2026-12-12:
  NVIDIA's FastConformers (CC BY 4.0), measured against Kroko for word errors, translation, the wait
  and memory ([decision 0032](_agents/decisions/0032-nvidia-fastconformer-replaces-kroko.md));
  French and German recognize better, Spanish translates as well but its captions lack some accents.
- [x] **3b. Licence files in our own releases** `models-2`, `asr-1` and `punct-1` (High, S). Done
  2026-12-12 ([PR #13](https://github.com/tesfayecf/tradai/pull/13)): the licence text and a `NOTICE.md` are attached to each release
  (`tool/upload_release_licences.sh`, [DEVELOP.md](DEVELOP.md#licence-files-of-our-releases)).
- [x] **3c. Notices of the code inside the native libraries** (ONNX Runtime's third-party notices,
  what sherpa-onnx links statically) on the licences page (High, S–M). Done 2026-12-12
  ([PR #13](https://github.com/tesfayecf/tradai/pull/13)): [decision 0028](_agents/decisions/0028-notices-of-the-code-inside-the-native-libraries.md).
- [x] **3d. Decide whether training-data terms bind a model** (High, S): the owner's call, recorded
  in a decision. Done 2026-12-12: the publisher's licence is enough, for every model
  ([decision 0031](_agents/decisions/0031-a-publishers-model-licence-is-enough.md)).
- [x] **4. Test on a real 4 GB phone** (Blocker, L): speed, memory, battery, crashes, and a listening
  test of every voice. Done 2026-12-14: the owner ran the app on their own 4 GB phone and it works
  correctly. No figures were recorded, so the ARM measurements in
  [open questions](_agents/memory/open-questions.md) stay open.
- [x] **5. First-run polish** (High, M): show the download size and advise Wi-Fi, remove old packs,
  translate the interface. Large downloads are the main risk of people giving up. Done 2026-12-12
  in code ([PR #13](https://github.com/tesfayecf/tradai/pull/13)), untried on a phone (step 4): [decision 0029](_agents/decisions/0029-advice-before-large-downloads-and-removing-unused-packs.md),
  [decision 0030](_agents/decisions/0030-the-interface-in-the-languages-of-the-app.md).
- [ ] **6. Play compliance** (Blocker, M):
  - [ ] Developer account. A new personal account needs a closed test with 12 testers for 14 days;
    an organisation account may avoid that. Testers on a closed track have to buy a paid app.
  - [ ] A payments profile and the app's price, set before its first release on any track: Play
    never lets a free app become paid ([decision 0034](_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
  - [ ] App bundle with Play App Signing instead of the per-ABI APKs.
  - [ ] Target API level, the microphone foreground-service declaration, and 16 KB page-size support
    in the native libraries (not verified yet).
  - [ ] Store listing: Data Safety form, privacy policy, content rating, screenshots.
- [ ] **7. Closed test, then open beta, and measure retention** (High, M, 4–8 weeks). Tells whether
  monetizing is worth it. Testers on both tracks have to buy the paid app; internal testing is free.
- [ ] **8. Settle the price** (High, S) once step 7 shows whether people stay. The app is paid from
  its first release (step 6), and a paid app's price can change at any time. Still to decide:
  whether the APKs stay free on the GitHub releases, and whether to offer the app to organisations
  such as clinics, NGOs and schools
  ([decision 0034](_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
- [ ] **9. More languages** (Medium, L per language), only after retention is proven. The first
  wave, Italian, Dutch, Russian and Ukrainian, was added ahead of the gate at the owner's request
  (2026-12-12), with the tiny translation models for French and German
  ([decision 0033](_agents/decisions/0033-italian-dutch-russian-and-ukrainian.md)). Chinese, Arabic,
  Polish and Portuguese wait for the gate.
- [ ] **10. Ads, by replacing the phonemizer** (Low, XL), only if revenue justifies it. On Play,
  ads mean making the paid app free for good or a second, free app
  ([decision 0034](_agents/decisions/0034-a-price-on-google-play-first-ads-perhaps-later.md)).
- [ ] **11. iOS** (Low, L).

## Gates

- **After step 4:** if the app cannot run reliably on a budget phone, stop and fix that first.
- **After step 7:** require a few thousand active users and a 30-day retention that holds before
  investing in more languages or ads.
