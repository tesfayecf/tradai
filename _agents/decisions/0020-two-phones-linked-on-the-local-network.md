# 0020: Two phones linked on the local network

- **Status:** Accepted
- **Date:** 2026-12-08

## Context

Until now the app was one phone shared by two people, half-duplex, and the network was used only
to download packs. The project owner asked for two people to connect their apps, each listening to
the other person's live translation in headphones while speaking to their own phone, with one hard
requirement: nothing may pass through a server; the link must be local, over Wi-Fi or Bluetooth.

How comparable products do it, researched for this change:

- Microsoft Translator's [multi-device conversation](https://www.microsoft.com/en-us/translator/business/live/):
  a host starts a conversation and gets a code and a QR code; others join with it and each picks
  their own language. Every message goes through Microsoft's service.
- Apple's [Live Translation with AirPods](https://support.apple.com/en-us/123185): when both people
  wear supported AirPods, each hears the other in their chosen language; after the languages are
  downloaded, processing happens on the iPhone. Without AirPods, the iPhone shows the translation
  or plays it aloud. A test by Which? found hearing the speaker and the translation at once
  distracting.
- [Timekettle](https://timekettle.co/pages/product-compare) earbuds: each person wears one earbud,
  or the phone listens on a table and the translation plays in an ear; offline only with packages
  downloaded beforehand.

Standards and platform guidance:

- Bluetooth Secure Simple Pairing's [numeric comparison](https://www.bluetooth.com/learn-about-bluetooth/bluetooth-technology/bluetooth-security/method-vulnerability/):
  both devices show a six-digit value that the person confirms on both; a device in between
  matches it with a probability of one in a million, if the person really compares. The Bluetooth
  SIG advises telling people not to type the value into the other device.
- Android's [local network permission](https://developer.android.com/privacy-and-security/local-network-permission):
  apps that target API 37 (Android 17) need the runtime permission `ACCESS_LOCAL_NETWORK` to reach
  local devices; apps that target 36, like this one, reach them through `INTERNET`.
- Android's [audio output guide](https://developer.android.com/media/platform/output):
  `ACTION_AUDIO_BECOMING_NOISY` comes when output is about to move to the loudspeaker (headphones
  unplugged, a Bluetooth sink gone); players should pause.
- Android's [low-latency Wi-Fi lock](https://source.android.com/docs/core/connect/wifi-low-latency)
  turns Wi-Fi power save off while the app holding it is in the foreground with the screen on.

## Decision

- **Transport.** TCP between the two phones, on a shared Wi-Fi network or on one phone's hotspot,
  which needs neither internet nor a router. Phones announce themselves and find each other with
  DNS-SD (`_tradai._tcp`, Android's `NsdManager`), port 47862 by default. A phone also probes its
  Wi-Fi gateway on that port, which finds the other phone when it is the hotspot and discovery does
  not reach it, and a person can type the other phone's address. Code: `lib/link/`,
  `LocalLink.kt`, channel `tradai/link`.
- **Security.** X25519 key agreement in a commit-then-reveal exchange, so that the six digits both
  people compare, as in Bluetooth's numeric comparison, reveal a device in between; HKDF-SHA256 key
  derivation; ChaCha20-Poly1305 on every message; a resume ticket reconnects after a drop without
  a new code. All in our own pure Dart (`lib/link/crypto/`), tested against the RFC 7748, 8439,
  4231 and 5869 and FIPS 180-4 vectors. Phones are announced by their model name (`Build.MODEL`),
  not the owner's device name.
- **Text, not audio.** Each phone recognizes its own person and sends text: live captions, the
  final text with its loudness and length, "still talking" every second, and, back from the
  listener's phone, what it heard (translation, done, failed or dropped). The listener's phone
  translates into its person's language and speaks it. Each phone needs the voice detector, its
  own person's recognizer and voice, and one translation direction (`Catalog.linkedPacks`).
- **Full duplex with headphones.** With headphones (wired, USB, Bluetooth, hearing aids;
  `AudioRoutes.kt`, channel `tradai/route`) the microphone stays on while the translation plays,
  and the person can stop the translation; on the loudspeaker the phone stays half-duplex.
  Unplugging stops the clip that plays.
- **Two phones in one room.** Each phone hears both people. A phone drops its copy of an utterance
  when the other phone heard the same speech at least 8 dB louder over at least half of it, and
  ignores what it hears while the other phone plays a translation on its loudspeaker
  (`lib/conversation/cross_talk.dart`).
- **Screens.** A button between the two halves opens the link screen: this phone's language and
  name, the phones nearby, help for when they do not show, the code to compare, then the
  conversation for this phone's person. Leaving the screen ends the link.
- **Android.** While the link screen is open: a low-latency Wi-Fi lock, and, when Wi-Fi is not the
  default network (a hotspot without internet while mobile data is on), the process is bound to
  Wi-Fi, following network changes. New permissions: `ACCESS_NETWORK_STATE` and `WAKE_LOCK`.
- **Rule 8 of `AGENTS.md`** now reads: the network is used only to download packs and to link two
  phones directly on the local network.

## Rationale

- The owner's requirements: no server, Wi-Fi or Bluetooth, the translation in headphones, talking
  while listening.
- Wi-Fi first: TCP over Wi-Fi or a hotspot needs no new dependency
  ([decision 0003](0003-minimal-dependencies-own-platform-code.md)), no system pairing and no new
  runtime permission at target 36, and a hotspot covers places without a shared network.
- Text instead of audio: a phone hears its own person best, close to its microphone and with the
  recognizer of their language; an utterance is a few hundred bytes instead of an audio stream; the
  voice never leaves the phone; and each phone needs packs only for its own person plus one
  translation direction.
- Comparing a code is how devices pair without a shared secret (Bluetooth's numeric comparison);
  the commitment makes the six digits worth comparing.
- Full duplex only with headphones: on the loudspeaker the phone would recognize the translation it
  plays, which half-duplex prevents. The platform's becoming-noisy hint asks players to stop when
  sound is about to move to the loudspeaker.
- The cross-talk margin (8 dB) and overlap (50 %) are first estimates, not measurements
  ([open questions](../memory/open-questions.md)).

## Alternatives considered

- **Google Nearby Connections:** needs Google Play services, a dependency that is not on every
  phone.
- **Bluetooth (RFCOMM or BLE):** deferred: runtime permissions, and the radio is shared with
  Bluetooth headphones.
- **Wi-Fi Direct or Wi-Fi Aware:** deferred: system dialogs, more permissions and uneven support
  across phones.
- **A hotspot made by the app (`LocalOnlyHotspot`) shared by a QR code:** deferred: needs location
  or nearby-devices permissions and a QR reader of our own.
- **TLS (`SecureSocket`):** needs certificates, and `dart:io` offers no way to bind a compared
  code to the key exchange.
- **Cryptography in Kotlin (`javax.crypto`):** would tie the protocol to Android; iOS would need a
  second implementation.
- **Sending audio:** more bandwidth, the voice leaves the speaker's phone, and the listener's phone
  would recognize speech that went through a network codec.
- **A relay server:** excluded by the owner.

## Consequences

- The link works on a shared Wi-Fi network or a hotspot; networks that keep their devices apart
  (hotels, cafés) need a hotspot, which the link screen's help says.
- Each phone needs fewer packs than the shared phone; the link screen offers the missing ones.
- Targeting API 37 will need `ACCESS_LOCAL_NETWORK`; iOS needs its own discovery and local network
  usage description. Both, the thresholds, Bluetooth speakers counted as headphones and the test
  on two physical phones are in [open questions](../memory/open-questions.md).
- The link screens are in English, like the rest of the app outside the panel hints.
