# 0029: Advice before large downloads, and removing packs nothing uses

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

Step 5 of the roadmap to monetization (first-run experience) asks for the download size to be shown,
Wi-Fi to be advised, and old packs to be removed. The packs screen already showed each pack's size
and "Download all (X MB)", but nothing told a person on mobile data that a pair of languages is
440 to 700 MB. Separately, every pack whose id changed ([decision 0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md),
[0013](0013-chinese-and-russian-are-no-longer-offered.md), the English and Catalan recognizers) stayed
on the phones that had it, and nothing deleted it
(this was an open question; 60 to 73 MB per voice).

## Decision

- **Advice.** A download of at least `largeDownloadBytes` (50 MB, `lib/ui/download_advice.dart`) that
  the user starts from the packs screen (Download all, or one pack) first asks the platform whether
  the network the app's traffic uses is metered (`NativeBridge.networkCost`, method `isUnmetered`
  on `tradai/native`; `ConnectivityManager`, `NET_CAPABILITY_NOT_METERED`).
  - Unmetered (Wi-Fi): the download starts.
  - Metered (mobile data, or a Wi-Fi network marked metered): a dialog says "This is about N MB. Use
    Wi-Fi to avoid mobile data charges." with Download anyway and Cancel.
  - Unknown (no network, the query failed): the download starts, and a message gives softer advice.
    Detection never blocks a download.
  - The network examined is the one the process is bound to, when it is bound
    ([decision 0020](0020-two-phones-linked-on-the-local-network.md) binds it to Wi-Fi while the link
    screen is open), otherwise the default one: that is the one a download goes through.
  - The total size is also written in the packs screen's summary ("N of M packs to download (X MB in
    all)"), next to the one in the button and in the notice of the conversation screen. `ACCESS_NETWORK_STATE`
    was already in the manifest (decision 0020).
- **Removal.** `PackStore` lists as obsolete every folder directly inside the packs folder that holds
  the `.installed` marker and is not an id of `Catalog.packs` (folders starting with `.`, such as
  `.downloads`, files and links are skipped; a folder without the marker is not listed, because
  only an installation or an import writes the marker). The packs screen shows them under "No longer
  used" with their size, a delete button each and "Remove all (frees X MB)". Every deletion asks for
  confirmation and `removeObsolete` refuses an id the catalog offers or that was not listed. Nothing is
  deleted automatically.

## Rationale

The threshold is a choice, not a measurement (Rationale not documented beyond this): it separates
the small packs (the voice activity detector, punctuation, the tiny translation models of 37 MB, the
Catalan male voice of 13 MB) from the ones that can cost money (recognizers, the other voices of 60 to
73 MB, the larger translation models), and a language pair is several hundred MB. The sizes are the
catalog's `downloadBytes`. Not deleting automatically was the project owner's instruction for this change: a button is safer
than removing files from a phone without being asked. Listing by "not in the catalog" instead of
by a list of old ids also covers ids that a later version retires; the old ids known today (from
the history of `lib/catalog/catalog.dart`, listed in `test/catalog/obsolete_packs_test.dart`) are
checked against the catalog by a test.

## Alternatives considered

- **Ask before every download:** even 13 MB would ask; rejected, hence the threshold. **Only
  advise, never ask:** people on mobile data would download without noticing; rejected for a
  metered network, kept for an unknown one.
- **A fixed list of old ids to delete:** misses ids that a later version retires, and must be
  maintained; rejected in favour of the catalog as the single list.
- **Delete obsolete packs at startup:** rejected, see the rationale.
- **`NetworkCapabilities.TRANSPORT_WIFI` instead of the metered flag:** a phone's hotspot or a
  Wi-Fi network the user marked metered is Wi-Fi and may still cost money; the flag says that.

## Consequences

- The Kotlin side has one more small method. The advice is not verified on a physical phone (see
  [open questions](../memory/open-questions.md)).
- Folders an earlier build of the app left without a marker are not listed and stay.
- Anything a user imports with the folder import and that has a marker but is not a catalog id
  appears under "No longer used" (the import accepts any folder name matching its pattern, and the
  user chooses to delete it).
