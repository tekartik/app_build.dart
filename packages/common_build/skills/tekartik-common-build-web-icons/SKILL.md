---
name: tekartik-common-build-web-icons
description: >-
  Use when a web app (Flutter web, jaspr) has, or should have, an svg logo and
  needs its png icons (manifest install icons, maskable icons, the iOS home
  screen icon, a png favicon) drawn from it, or a favicon.ico, or any page
  captured to a png in headless Chrome, with package:tekartik_common_build:
  writeSvgWebIcons, withPageImages, PageImageCapture, captureFaviconIco.
---

# tekartik_common_build: web icons from an svg logo

The svg logo is the source (Alex: "always svg based"): `web/logo.svg`, used
as is by the browser favicon (`<link rel="icon" type="image/svg+xml">`) and
by the web splash (`tekaly_app_splash.js` `data-logo="logo.svg"`). The pngs
the rest needs are drawn from it in headless Chrome, never edited by hand:

```dart
// tool/web_icons.dart — run with: dart run tool/web_icons.dart
import 'package:tekartik_common_build/headless_chrome.dart';

Future<void> main() async {
  await writeSvgWebIcons(webDir: '../my_app/web');
}
```

`writeSvgWebIcons(webDir:, svg: 'logo.svg')` writes, in `webDir`:

| File | Size | What |
|---|---|---|
| `icons/Icon-192.png`, `icons/Icon-512.png` | 192, 512 | the logo as drawn, corners transparent |
| `icons/Icon-maskable-192.png`, `icons/Icon-maskable-512.png` | 192, 512 | tile square, marks at 80 % (safe zone) |
| `icons/apple-touch-icon.png` | 180 | tile square, opaque (iOS rounds it) |
| `favicon.png` | 64 | the logo as drawn |

## The svg

A 512 × 512 `viewBox`, so the variants can be made by css:

```svg
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <rect class="tile" width="512" height="512" rx="112" fill="#00796B"/>
  <g class="mark"><!-- the drawing, white on the tile --></g>
</svg>
```

- `rect.tile`: the background, its corners rounded by `rx` (set to 0 for the
  maskable and the apple icon).
- `.mark`: the rest; scaled to 80 % around the center for the maskable icon.
  Keep the drawing inside about 72 % of the tile for small sizes (16 px).

## The html

```html
<link rel="apple-touch-icon" href="icons/apple-touch-icon.png">
<link rel="icon" type="image/png" sizes="64x64" href="favicon.png"/>
<link rel="icon" type="image/svg+xml" href="logo.svg"/>
```

`manifest.json` lists the four `icons/Icon-*.png`, the maskable ones with
`"purpose": "maskable"`.

## Other captures

`withPageImages(root:, pages:, action: (capture) ...)` serves a folder (and
pages made in code) and gives a `capture(path, width:, height:, file:)` of a
page into a png, transparent where the page paints nothing (share images,
icons). `captureFaviconIco(capture, '/logo.svg', icoFile: ...)` writes a
16/32/48 favicon.ico.
