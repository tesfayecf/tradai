# Google Play listing and brand

| Path | What is there |
| --- | --- |
| [`play-console.md`](play-console.md) | The texts of the listing and the answers to every form |
| `play/` | Icon, feature graphic and six phone screenshots, in the sizes Play asks for |
| `brand/index.html` | The chosen icon, colours, typeface and banner, and the four earlier proposals; open it in a browser |
| `brand/<proposal>/` | The icon (SVG and 512 px) and the banner of each |

The privacy policy is a web page of its own: [`docs/privacy/index.html`](../docs/privacy/index.html).

The app and the images in `play/` use "One voice"
([decision 0058](../_agents/decisions/0058-the-icon-is-one-voice-across-the-line.md)): `chosen` in
[`tool/store/render.mjs`](../tool/store/render.mjs).

The same program draws the app's own icons into `android/app/src/main/res/`:

| Files | Used by |
| --- | --- |
| `mipmap-anydpi-v26/`, `drawable/ic_launcher_foreground.xml`, `values/ic_launcher_background.xml` | Android 8 and later: the launcher cuts out its own shape |
| `drawable/ic_launcher_monochrome.xml` | Android 13 and later, when the person turns on themed icons |
| `mipmap-{m,h,xh,xxh,xxxh}dpi/ic_launcher.png` and `ic_launcher_round.png` | Android 7: 48, 72, 96, 144 and 192 px |
| `drawable/ic_stat_voice.xml` | The notification while the app listens |

iOS still has Flutter's default icon.

## Drawing the images again

The screenshots are the app's real screens, rendered without a device with example conversations.
Everything in `play/`, `brand/` and the files above is generated; do not edit it by hand. Needs Google Chrome and, for
the typefaces, internet.

```bash
. tool/env.sh
mkdir -p build/shots-store
SHOTS=build/shots-store SHOTS_PLAIN_NAMES=1 SHOTS_SIZE=400x860 SHOTS_SCALE=3 \
  SHOTS_FALLBACK_FONT=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf \
  flutter test test/screens_preview_test.dart
node tool/store/render.mjs build/shots-store
```
