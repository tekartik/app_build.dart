## 1.2.0

- A tool stopped or killed leaves no Chrome behind: `closeChromeOnSignal()`
  in its `main` closes the Chromes it opened (Ctrl+C, the stop button of an
  IDE; on in `web_run` and `FlutterScenarioTool.main`), and the first Chrome
  a tool opens deletes the profiles left by the killed ones.
- `writeSvgWebIcons`: the png icons of a web app (install, maskable, iOS
  home screen, favicon) drawn from its svg logo in headless Chrome; skill
  `tekartik-common-build-web-icons`.
- `webRun`: a work folder per run, deleted at the end. Two runs at once of
  scripts with the same name shared one: the other script could be the one
  run, or its compilation fail.
- `PageScreenshotter.capture` and the site and Flutter web screenshots: a url
  with a fragment is loaded again for each view (it waited for a load event
  that never came), and a site that does not answer throws a `CdpException`
  (the error page of Chrome was the picture).
- `StaticSiteServer`: a path that is not utf-8 (`/%FF`) answers 404, not 500.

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
