# 0034: A price on Google Play first; ads perhaps later

- **Status:** Accepted
- **Date:** 2026-12-14

## Context

Step 0 of the [roadmap](../../ROADMAP.md) asks for a revenue model before the app goes to Google
Play. The roadmap recommended no ads, and offered three ways to earn money instead: a Play purchase,
a supporter purchase or donations. Ads need a proprietary SDK such as AdMob, and bundling one in
the app conflicts with the GPL while `piper_phonemize` is in it
([decision 0007](0007-piper-voices-and-gpl-licence.md); "GPL and ad SDKs" in
[open questions](../memory/open-questions.md)). No phonemizer without the GPL covers Catalan,
Slovak or German.

The app is GPL-3.0-or-later, its repository is public
([decision 0012](0012-the-repository-is-public.md)), and its APKs are attached to the GitHub
releases (`v0.3.0` and earlier) at no charge.

## Decision

1. **Tradai is sold on Google Play for a price**, as a paid app. People buy it once, from the store
   listing.
2. **Ads may be added later.** Nothing is built for them now. They stay roadmap step 10 and need a
   phonemizer that is not under the GPL first.

## Rationale

The project owner decided this on 2026-12-14.

Leaving ads out for now follows the evidence above: an ad SDK cannot go into the app while
`piper_phonemize` is in it.

Why a price rather than a supporter purchase or donations: Rationale not documented (see
[open questions](../memory/open-questions.md)).

## Alternatives considered

- **Free, with an optional supporter purchase through Play Billing:** offered by the roadmap and
  not chosen. It would need the Play Billing client library, a new dependency whose licence was
  not checked ([decision 0003](0003-minimal-dependencies-own-platform-code.md)).
- **Free, with donations linked from the store listing and the website:** offered by the roadmap
  and not chosen.
- **Ads now:** not possible without replacing the phonemizer (roadmap step 10).

## Consequences

- **No code changes and no new dependency.** The price is set in the Play Console, and the app
  needs no billing library to be sold.
- **The app must be paid from its first release on Play.** Google Play lets a paid app become
  free, but never a free app become paid; making a free app paid needs a new app with a new
  package name
  ([Play Console Help, "Set up your app's prices"](https://support.google.com/googleplay/android-developer/answer/6334373)).
  So the price has to be set before the first release on any track, and the developer account
  needs a payments profile to sell. This moves the price from roadmap step 8 into step 6.
- **Testers on a closed or an open track have to buy a paid app**; only internal testing installs
  it at no charge
  ([Play Console Help, "Set up an open, closed, or internal test"](https://support.google.com/googleplay/android-developer/answer/9845334)).
  This touches the closed test with 12 testers for 14 days that a new personal account needs, and
  the open beta of roadmap step 7. Whether promotion codes can give the testers the app for free
  was not checked.
- **Anyone may rebuild the app.** The GPL lets anyone build it from the public source and give it
  away, so, as the roadmap put it, the price buys convenience and support, not exclusive access.
  Whether the APKs keep appearing free on the GitHub releases is not decided.
- **Ads later have two shapes on Play**, because of the rule above: the paid app becomes free with
  ads, which cannot be undone, or a second, free app with another application id. Neither is
  decided.
