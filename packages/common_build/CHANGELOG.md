## 1.2.0

- `writeSvgWebIcons`: the png icons of a web app (install, maskable, iOS
  home screen, favicon) drawn from its svg logo in headless Chrome; skill
  `tekartik-common-build-web-icons`.

## 1.1.0

- `withPageImages`: pages of a local server captured at a given size into
  pngs in headless Chrome (share images, icons), transparent where the page
  paints nothing; `captureFaviconIco` (16, 32 and 48 pixels of an svg).
- `StaticSiteServer.start(pages:)`: pages made in code (a page rendered from
  a component, an svg) served before the files.
- `PageScreenshotter.capture(transparent:)`.
- `icoFromPngs` (`ico.dart`): a favicon from pngs.
- `scriptPackagePath` (`script_package_path.dart`): the package folder of
  the running tool script, whatever the current folder.
