# 0058: The icon is one voice across the line

- **Status:** Accepted
- **Date:** 2026-12-29

## Context

The app had Flutter's default launcher icon, and the notification while it listens had a stock microphone of
Android's. Four proposals existed in `store/brand/`; none had been chosen. The owner asked for a new icon, in every
size and with the banner that the Android app needs.

## Decision

1. **The mark is "One voice"**: a sound wave of five bars, cut by the line between two people, yellow (`#FFC24B`)
   above it and mint (`#8CE3D4`) below, on dark green (`#00352F`). After half a turn it is the same mark with the
   colours swapped.
2. **Every size is drawn by `tool/store/render.mjs`**, for the app and for Google Play. No image is edited by hand.
3. **The notification uses the same wave** in white.

## Rationale

The owner picked it (option K) among twelve sketches of the same idea. The line stands for the split screen, and the
wave for what the app does: a voice goes in on one side and comes out in the other language. Mint and dark green were
already the app's colours.

## Alternatives considered

- **The four proposals** in `store/brand/`: kept there for reference.
- **A dark wave over a yellow and a mint half**, which was the agent's choice: brighter on a home screen.
- **Yellow and dark halves whose bars swap colours:** the dark bars grow into the dark half and look like a skyline.

## Consequences

- Android 8 and later get layers and a themed icon; Android 7 gets PNG files.
- iOS still has Flutter's default icon.
- The notifications of the background downloads (`feat/app`) still use Android's stock icons.
- Not looked at on a phone.
