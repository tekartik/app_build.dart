## 0.1.9

- `JasprSiteFlavor(rewrites:)`: the `rewrites` of the flavor in
  `firebase.json` (a function at an url of the site, one per flavor). Opt-in.

## 0.1.8

- `JasprSite(packageAssets:)` and `jasprBuildRemoveLeftovers(packageAssets:)`:
  the files of other packages the pages use (`packages/<package>/...`, a
  folder ending with `/` or a file) are kept in the build, the rest of
  `packages/` is deleted as before (the festenao_jaspr fonts, served once
  from their package instead of a copy in each site). It returns the files
  kept. Opt-in, the default is unchanged.
- `firebase.json`: a year of cache (immutable) on `/packages/*/fonts/**`,
  as on `/fonts/**`.

## 0.1.7

- `jaspr_screenshot.dart` exports the image captures of
  tekartik_common_build 1.1.0: `withPageImages` (a share image page
  rendered in the tool, an svg icon, captured at a given size into a png),
  `captureFaviconIco`, `icoFromPngs`, `StaticSitePages`.
- `jaspr_build.dart` exports `scriptPackagePath`: the site package of a
  tool (`tool/<tool>.dart`), whatever the current folder.

## 0.1.6

- `JasprSite` is a `CommonAppBuilder` (tekartik_common_build): `build`
  first writes the site's generated `lib/src/version.dart` from the pubspec
  version (`generateVersionIfNeeded`, nothing for a site without one), so
  a version shown on the pages is the one built; `bumpVersion` too.
- `JasprSite.build` no longer runs `dart pub get` first: the `dart run` of
  `jaspr build` resolves the dependencies itself when needed.

## 0.1.5

- `JasprSite.check`: a tag written in a comment or in the text of a
  `script`, `style`, `textarea` or `title` (an inline script building an
  `<img src="...">` string) is no longer read as a link of the page; a
  `<script src>` is still checked.

## 0.1.4

- `JasprSite.build` on Windows: jaspr is started with the Dart that runs
  the tool (`dartExecutable`), not `dart` by its name, a batch file there:
  cmd read the `|` of the sitemap exclude pattern as a pipe ("The system
  cannot find the path specified").

## 0.1.3

- `jaspr_screenshot.dart`: the screens of a Flutter web app,
  `captureFlutterWebScreenshots` (a build served as a single page app, or a
  deployed app; each page in its language through `navigator.languages`) and
  `FlutterWebScreenshotter` (real time: the `flutter-view`, the
  tekartik_web_splash splash hidden, then a settle time);
  `headlessChromeFlutterArguments` (swiftshader, else CanvasKit stays white).
- `StaticSiteServer.start(spa: true)`: the unknown paths without an extension
  serve `index.html` (the path url strategy, as the Hosting rewrite).
- `captureSiteScreenshots(url:)`: a site served elsewhere (a server, a
  deployed site) instead of a built folder; the shared pieces
  `captureScreenshotFiles`, `withScreenshotSite`, `screenshotPageUrl` (a
  page path with its query).

## 0.1.2

- `jaspr_screenshot.dart`: screenshots of a built site with headless Chrome
  (DevTools protocol), moved from the tekartik.com site tools:
  `jasprSiteScreenshots` (every page of a build, each language, desktop and
  phone), `captureSiteScreenshots`, `jasprBuildScreenshotPages`, and the
  pieces (`StaticSiteServer`, `HeadlessChrome`, `PageScreenshotter`,
  `CdpSession`, `ScreenshotView`). Needs process_run 1.4.0.

## 0.1.1

- i18n: the default language pages are copied to `i18n/<default>/` too.
  Firebase Hosting serves the first language of the browser that has an i18n
  folder, so without them a browser asking for English then French got
  French (the Hosting emulator does not behave so, Hosting does).
- i18n: the pages are sent with `max-age=0, s-maxage=300`: a browser must
  revalidate them after a language switch (its cache ignores the language
  cookie), the CDN keeps caching them.
- Checks: every default language page has its `i18n/<default>/` copy; the
  canonical and hreflang links of the 404 pages are not followed.

## 0.1.0

- Initial version, extracted from the site tools of sondelio, buzzerelio and
  chordelio: `JasprSite` (build, post build steps, check, deploy, serve),
  `JasprSiteFlavor`, `firebase.json` from the flavors, i18n copies for
  Firebase Hosting language rewrites, `jasprSiteCheck`, `pubspecVersion`,
  `webpConvert` and a console menu (`jaspr_build_menu.dart`).
