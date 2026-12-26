# Google Play listing and brand

| Path | What is there |
| --- | --- |
| [`play-console.md`](play-console.md) | The texts of the listing and the answers to every form |
| `play/` | Icon, feature graphic and six phone screenshots, in the sizes Play asks for |
| `brand/index.html` | Four proposals for the icon, colours, typeface and banner; open it in a browser |
| `brand/<proposal>/` | The icon (SVG and 512 px) and the banner of each proposal |

The privacy policy is a web page of its own: [`docs/privacy/index.html`](../docs/privacy/index.html).

No proposal has been chosen yet: the app still has Flutter's default launcher icon, and the images in
`play/` use the recommended one, "Face to face". Another choice is one line in
[`tool/store/render.mjs`](../tool/store/render.mjs) (`chosen`).

## Drawing the images again

The screenshots are the app's real screens, rendered without a device with example conversations.
Everything in `play/` and `brand/` is generated; do not edit it by hand. Needs Google Chrome and, for
the typefaces, internet.

```bash
. tool/env.sh
mkdir -p build/shots-store
SHOTS=build/shots-store SHOTS_PLAIN_NAMES=1 SHOTS_SIZE=400x860 SHOTS_SCALE=3 \
  SHOTS_FALLBACK_FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
  flutter test test/screens_preview_test.dart
node tool/store/render.mjs build/shots-store
```
