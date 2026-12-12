# 0031: A publisher's model licence is enough; training-data terms do not bind the app

- **Status:** Accepted
- **Date:** 2026-12-12

## Context

[Decision 0027](0027-licences-of-the-models-and-native-libraries.md) audited the licence of every
model and recorded the training data each model card names, without judging whether the terms of
that data bind a model published under its own licence. Step 3d of the [roadmap](../../ROADMAP.md)
asked the owner to decide. The data whose terms are not clear, as the audit recorded it:

- **Slovak recognizer (`asr-sk`):** Greenie audiobooks, "scraped 2026-11-11", no licence stated;
  TEDxSK, "Creative Commons 3.0", variant not given; Common Voice 27.0 and Lili from the Mozilla
  Data Collective, not checked.
- **Catalan punctuation (`punct-romance`):** StatMT News Crawl and, for Catalan, OpenSubtitles.
- **Opus-MT translation models:** OPUS corpora, the tiny models largely subtitles.

## Decision

The licence the publisher of a model gives it is the licence that counts. The app ships and
downloads a model when that licence allows it, whatever data the model card names as its training
data. This holds for every model, Slovak included.

Piper voices stay under [decision 0026](0026-voices-whose-whole-licence-chain-allows-commercial-use.md),
because Piper's own licensing page ties a voice to its datasets: that is the publisher's own term,
not a judgement about training data.

## Rationale

The project owner decided this on 2026-12-12. The owner gave no further reason, and none is
documented elsewhere in the repository.

## Alternatives considered

- **Accept the publisher's licence for every model except Slovak, and ask the author of the Slovak
  model about the Greenie and TEDxSK data:** proposed to the owner and not chosen.
- **Ship only models whose training data is fully licensed:** not chosen. It would remove the Slovak
  recognizer and probably the translation models.

## Consequences

- **The risk is accepted, not removed.** The licence of the Greenie data is still not stated, the
  variant of the TEDxSK licence is still not given, and the Common Voice 27.0 and Lili terms were not
  checked. Nobody has asked the author of the Slovak model.
- **No lawyer has reviewed this.** The owner did not decide on a legal review before the first paid
  release.
- **Nothing changes in the app or the catalog.** The licences page already shows each pack's licence
  and source ([decision 0027](0027-licences-of-the-models-and-native-libraries.md)).
- **A model added later** is judged by its publisher's licence alone, unless this decision is
  superseded.
