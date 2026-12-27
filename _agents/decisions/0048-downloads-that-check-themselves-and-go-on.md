# 0048: Downloads that check themselves and go on by themselves

- **Status:** Accepted
- **Date:** 2026-12-27

## Context

Downloading the languages is the first thing a new person does: 485 MB for Spanish and English, in up
to 300 files of the catalog. Until now a pack counted as downloaded when its files had the right
**size**, so damaged bytes showed only when a model failed to load or answered nonsense
([lessons learned](../memory/lessons-learned.md), "A pack can be complete in size and wrong in
content"). A dropped connection ended the download with an English exception text. Nothing looked at
the free space. The owner's brief asks for a checksum in the catalog, checked once and never at the
start of the app; a download that resumes with growing pauses and says so; and the free space checked
before (`.tmp/APP.md`, stream B, 27 December 2026).

## Decision

- **A digest for every file.** `lib/catalog/digests.dart` maps every URL of the catalog to its
  SHA-256; a test fails when one is missing. `tool/pack_digests.dart` writes it from what the publisher
  says: the `digest` of a GitHub release asset, the SHA-256 of a large file on Hugging Face. Two of
  the 299 files have neither and were hashed from the bytes their exact URL serves:
  `silero_vad_v5.onnx` (sherpa-onnx, uploaded before GitHub kept digests; the same value stands in
  that release's `checksum.txt`) and the `tokens.txt` of the Slovak recognizer (too small for LFS; its
  git blob id is the one Hugging Face lists).
- **Two releases are not published yet.** The 39 digests of `asr-6` and `models-6` are those of the
  staged files (`sha256sum` lists of the model work). When the releases are published,
  `dart run tool/pack_digests.dart --check` must report no problem before an app that uses them is
  built.
- **Checked once, when a file is complete**, whole (also after a resume), before it gets its final
  name; then never again. An installed pack is recognized by its marker and sizes as before, so
  packs installed by earlier versions stay, without a download or a hash.
- **In Dart, in an isolate of its own.** The streaming form of the SHA-256 the link already had
  (`lib/link/crypto/sha256.dart`) reads the finished file in 1 MB pieces.
- **What went wrong is typed** (`DownloadFailure`), and decides what happens next:
  | Failure | What the app does |
  | --- | --- |
  | No connection, dropped, silent for 30 s | Goes on where it stopped after 1, 2, 4, 8, 15, then every 30 s, without end; any byte that arrives starts the row again; "Try now" skips the wait |
  | HTTP 5xx, 408, 429, TLS | The same pauses, six attempts in a row |
  | Damaged, another size, a range that does not fit | Deletes the file and fetches it from its start, twice at most; the same limit holds for a server that cannot resume, so a download never wastes more than twice a file |
  | HTTP 404 and other 4xx, storage full or not writable | Stops at once and says why |
- **Free space.** `PackInstaller.needs` computes the most space the download needs at any moment: an
  archive exists beside its unpacked `.tar` and the files taken from it, and what earlier attempts left
  counts as had. The sizes of the seven archives once unpacked are in `lib/catalog/unpacked_sizes.dart`
  (also enforced by a test). With less than that and 20 MB of reserve the download does not start, and
  the message says how much is missing. A phone that does not answer never blocks a download.
- **The files of a pack share their connections** (`DownloadClient`), dropped after any failure because
  those of another network hang. A translation pack is up to seven small files, and opening a secure
  connection for each took 0.6 to 3.2 s more per pack from the development server.
- **One download, one bar.** `PackStore` runs one download of any number of packs and reports its
  bytes, its fraction (unpacking included) and the time left from the speed of the last ten seconds.
- **The packs in plain words.** The packs screen shows languages, one button and one bar; the packs
  one by one, their sizes, ids and deletion are under "Details", by language. Names come from
  `AppStrings`, not from the English titles of the catalog.

## Rationale

- **The catalog's own table instead of new fields in its entries:** the entries were being edited for
  round 2 of the models at the same time, and a generated file cannot be mistyped.
- **Dart instead of `MessageDigest` in Kotlin:** measured on the development server (compiled ahead
  of time, one core): 100 to 125 MB/s for the 131 MB encoder, 1.3 s. A phone is slower (not measured);
  even at a quarter of that speed 485 MB take about 20 s in all, spread over the download, in the
  background, while unpacking one archive takes longer. One implementation also serves
  `tool/fetch_packs.dart`, and needs no fallback.
- **After the download instead of while bytes arrive:** a resumed download has to hash its start
  again anyway, and hashing on the main isolate would cost the interface frames.
- **No end to the attempts without a connection:** a phone in a tunnel or away from Wi-Fi goes on
  without a tap, and one attempt every 30 s costs nearly nothing. The other limits exist because each
  attempt there downloads again or cannot help.
- The pauses, the limits, the 20 MB and the ten seconds are choices, not measurements.

## Alternatives considered

- **A digest in the `.installed` marker, compared at the start** (without hashing): it would notice a
  file replaced by one of the same size, which today needs a new pack id
  ([0038](0038-the-language-identifier-trained-further.md),
  [0043](0043-spanish-and-english-trained-further.md)). Packs installed before would still lack it,
  so the rule of the new id would stay; left for later.
- **Hashing imported packs too:** the import copies packs that `tool/fetch_packs.dart` checked on the
  computer (`--verify` now compares the digests as well); hashing them on the phone was not asked for.
- **`If-Range` with an `ETag`:** two servers and their redirects would have to agree on it; the digest of
  the whole file covers the same case.
- **Unpacking one pack while the next downloads:** would hide most of the unpacking but needs room
  for both at once; see the consequence on archives.

## Consequences

- **A new release needs its digests:** run `tool/pack_digests.dart` after changing the catalog (with
  `--staged` before it is published), and a new archive needs a line in `unpacked_sizes.dart`.
- **Replacing an asset of a published release breaks its download** in every app that has the old
  digest. That was forbidden before ([`DEVELOP.md`](../../DEVELOP.md#exporting-the-recognizers)); now it fails.
- **Archives are slow and need room.** Unpacking the Spanish recognizer (107 MB) took 32 s on the
  development server, so probably minutes on a budget phone, and Spanish and English need 571 MB of
  free space for a download of 485 MB. Publishing the six archives of the standard tier as single files in
  a release of our own, like the other recognizers, would remove both
  ([open questions](../memory/open-questions.md)).
- The link's SHA-256 now has a streaming form; its published test vectors cover both.
