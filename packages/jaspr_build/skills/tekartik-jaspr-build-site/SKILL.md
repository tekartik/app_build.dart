---
name: tekartik-jaspr-build-site
description: >-
  Use when a Dart tool/ script or dev menu must build, check, deploy or serve
  a jaspr static site (jaspr mode: static) on Firebase Hosting with
  package:tekartik_jaspr_build: JasprSite (build, postBuild, check,
  copyToHosting, deploy, buildAndDeploy, serve, definesFor, buildArguments,
  firebaseJson), JasprSiteFlavor (target, projectId, hostingId, url, noIndex,
  defines), JasprSiteHosting (headers, redirects), jasprSiteCheck,
  jasprSiteFirebaseJson, the jasprBuild* post build steps, i18n copies for
  Firebase Hosting language rewrites (English default, French by browser
  language), pubspecVersion, webpConvert, scriptPackagePath (the site
  package of a tool), the share images and favicons of a site
  (withPageImages, captureFaviconIco, icoFromPngs), jaspr_build_menu.dart
  (mainJasprSiteMenu, jasprSiteMenuContent), and the screenshots of a
  built site with headless Chrome in jaspr_screenshot.dart
  (jasprSiteScreenshots, captureSiteScreenshots, jasprBuildScreenshotPages,
  SiteScreenshotPage, ScreenshotView, StaticSiteServer, HeadlessChrome,
  PageScreenshotter, CdpSession; the last ones from tekartik_common_build
  headless_chrome.dart, exported again), and the screens of a Flutter web app
  (captureFlutterWebScreenshots, FlutterWebScreenshotter,
  headlessChromeFlutterArguments).
---

# tekartik_jaspr_build site

`JasprSite` describes a jaspr static site package and its Firebase Hosting
targets (`JasprSiteFlavor`). `build` runs the site's own `jaspr build` with
per flavor `--dart-define`s, then fixes the output for Hosting. `deploy` and
`serve` check the build, write `firebase.json` from the flavors and copy the
build to `deploy/firebase/hosting/public`. The package never imports jaspr.

```dart
import 'package:tekartik_jaspr_build/jaspr_build.dart';

const site = JasprSite(
  path: '.',
  definePrefix: 'MY',
  languages: ['en', 'fr'],
  flavors: [
    JasprSiteFlavor(
      target: 'dev',
      projectId: 'my-project',
      hostingId: 'my-site-dev',
      url: 'https://my-site-dev.web.app',
      noIndex: true,
    ),
  ],
);

Future<void> main() async {
  var dev = site.flavor('dev');
  await site.build(dev);
  print(await site.check(dev));
  await site.deploy(dev);
}
```

## Guidelines

### The site package

* Keep the jaspr site a standalone package (not a workspace member): its
  `jaspr_builder` and `jaspr_cli` pin the analyzer (0.23: analyzer 12, Dart
  3.13 at most; 0.24: analyzer 13+). `tekartik_jaspr_build` itself can be
  a dev dependency of the site or a dependency of a support package.
* The site must read `<definePrefix>_SITE_URL` and `<definePrefix>_SITE_NOINDEX`
  (`String.fromEnvironment`, `bool.fromEnvironment`), and
  `<definePrefix>_APP_VERSION` when `appVersion` is set. Extra values go in
  `JasprSiteFlavor.defines` by full name.
* To show the site's own version (a footer): opt in once with
  `generateVersion(force: true)` of tekartik_common_build (writes
  `lib/src/version.dart`, `pub_semver` in the site's dependencies), then
  read `packageVersionText`. `JasprSite` is a `CommonAppBuilder`: `build`
  rewrites the file from the pubspec version first, and
  `bumpVersion(patch: true)` bumps a version without a build number (no
  flag is the app default, which adds `+0`).
* A tool finds its site package with `scriptPackagePath()` (the nearest
  `pubspec.yaml` above the script), so it runs from any folder.
* An `@client` island of a dependency is registered in the site's
  generated client options as `<package>:<file>` (jaspr_builder's
  `client_module` runs on every package): run build_runner in the site
  after adding one, or the island stays server only.
* jaspr indents the html it renders: inline elements side by side get a
  space between them. A link inside a sentence is written as one
  `RawText`.
* Every page except the 404 ones needs exactly one canonical link on the
  flavor url, and `<meta name="robots" content="noindex, nofollow">` exactly
  when the flavor is `noIndex`. `check` fails otherwise.
* Write absolute `hreflang` alternates both ways between language versions.
  The French copy served at an English url is found through the English
  page's `hreflang="fr"` link, so localized slugs (`/legal/` and
  `/fr/mentions-legales/`) need nothing more.

### Flavors and targets

* `target` is the hosting target name in `firebase.json`; `deploy` binds it
  to `hostingId` with `firebase target:apply` (a git ignored `.firebaserc`).
* `url` has no trailing slash. It feeds canonical links (the site's code),
  the sitemap domain and robots.txt.
* `noIndex` drives robots.txt, the `X-Robots-Tag` header of the target and
  the site's noindex meta. Flip it in one place (a `siteLaunched` constant).
* Always build before deploying a flavor: the build carries a target marker
  (`.jaspr_site_target`) and `deploy` refuses a build made for another
  target.

### Languages

* `languages` lists the default language first (served at the root); the
  others live under `/<language>/`. The default is `['en', 'fr']`. A single
  language site passes one (`['fr']`) and gets no i18n.
* With several languages, the build copies each French page to
  `i18n/fr/<english path>`, the English pages to `i18n/en/` at their own
  paths, and `firebase.json` gets `"i18n": {"root": "/i18n"}`: a browser
  asking for French gets French at the English url. Render a French 404 at
  `/fr/404`: it becomes `i18n/fr/404.html`.
* Hosting serves the first browser language that has an `i18n/` folder: the
  `i18n/en/` copies are what keeps `en-US,en;q=0.9,fr;q=0.8` in English. The
  Hosting emulator does not show this; check language selection on the dev
  site with `curl -H 'Accept-Language: ...'`.
* With i18n, pages get `Cache-Control: public, max-age=0, s-maxage=300`:
  browsers revalidate (their cache ignores the language cookie), the CDN
  keeps its 5 minutes (it keys on language and cookie).
* The language link sets the cookie `firebase-language-override` (`en`,
  `fr`) so that a visitor's choice wins over the browser.
* Pages of the default language with no translation must be listed in
  `monolingualPaths` (regular expressions on the url path), or `check`
  reports them.

### Hosting rules

* Never edit the generated `firebase.json` by hand: put the site's own rules
  in `JasprSiteHosting(headers: [...], redirects: [...])`, written as in
  `firebase.json`. They are added to every target.
* Common rules: 5 minutes cache on pages and scripts, a year (immutable) on
  `/fonts/` and `/packages/*/fonts/`, a day on images.

### Files of other packages

* `jaspr build` writes the `lib/` of every package under
  `build/jaspr/packages/<package>/` (Dart sources included) and `jaspr
  serve` serves it there: a file shared by several sites (the Poppins fonts
  of festenao_jaspr) lives once in its package, never copied in each
  site's `web/`.
* The build deletes `packages/` but the `JasprSite.packageAssets`: a folder
  ending with `/` (`packages/festenao_jaspr/fonts/`, festenao_jaspr
  `festenaoJasprFontsFolder`) or a file. A page linking a file that was
  not kept fails the check (internal links).

## Examples

### A one-liner tool per action

```dart
import 'package:tekartik_jaspr_build/jaspr_build.dart';

String _appVersion() => pubspecVersion('../my_app');

const mySite = JasprSite(
  path: '../my_site',
  definePrefix: 'MY',
  appVersion: _appVersion,
  sitemapExclude: ['^/og'],
  monolingualPaths: ['^/changelog/'],
  hosting: JasprSiteHosting(
    redirects: [
      {'source': '/help', 'destination': '/faq/', 'type': 301},
    ],
  ),
  flavors: [
    JasprSiteFlavor(
      target: 'prod',
      projectId: 'my-project',
      hostingId: 'my-site',
      url: 'https://my.example.com',
      noIndex: false,
    ),
  ],
);

Future<void> main() async {
  await mySite.buildAndDeploy(mySite.flavor('prod'));
}
```

### A menu with the site's own entries

```dart
import 'package:tekartik_jaspr_build/jaspr_build.dart';
import 'package:tekartik_jaspr_build/jaspr_build_menu.dart';

const mySite = JasprSite(
  path: '.',
  definePrefix: 'MY',
  flavors: [
    JasprSiteFlavor(
      target: 'dev',
      projectId: 'my-project',
      hostingId: 'my-site-dev',
      url: 'https://my-site-dev.web.app',
      noIndex: true,
    ),
  ],
);

void main(List<String> arguments) {
  mainJasprSiteMenu(
    arguments,
    mySite,
    extra: () {
      menu('images', () {
        item('convert the logo', () async {
          await webpConvert('img/logo.png', 'web/logo.webp', width: 192);
        });
      });
    },
  );
}
```

### Checking a build, external links included

```dart
import 'package:tekartik_jaspr_build/jaspr_build.dart';

Future<void> main() async {
  var result = await jasprSiteCheck(
    'build/jaspr',
    url: 'https://my.example.com',
    noIndex: false,
    languages: ['en', 'fr'],
    external: true,
  );
  print(result);
}
```

### Share images and favicons

The tool renders its own pages (a share image component, an svg icon),
[withPageImages] serves them with the files of `web/` and captures each at
its size in headless Chrome, transparent where the page paints nothing:

```dart
import 'package:jaspr/server.dart';
import 'package:path/path.dart';
import 'package:tekartik_jaspr_build/jaspr_build.dart';
import 'package:tekartik_jaspr_build/jaspr_screenshot.dart';

Future<void> main() async {
  var site = scriptPackagePath();
  await withPageImages(
    root: join(site, 'web'),
    pages: (path) async => switch (path) {
      '/share/en.html' => (await renderComponent(shareImageDocument())).body,
      '/icon.svg' => iconSvg().codeUnits,
      _ => null,
    },
    action: (capture) async {
      await capture(
        '/share/en.html',
        width: 1200,
        height: 630,
        file: join(site, 'web', 'og', 'en.png'),
      );
      await captureFaviconIco(
        capture,
        '/icon.svg',
        icoFile: join(site, 'web', 'favicon.ico'),
      );
      await capture(
        '/icon.svg',
        width: 180,
        height: 180,
        file: join(site, 'web', 'apple-touch-icon.png'),
      );
    },
  );
}
```

### Screenshots of a build

Every page of the last build, each language next to the others
(`01_home_en_desktop.png`, `01_home_fr_desktop.png`...), on a desktop, a
phone and, with `dark`, a desktop at night; full page pngs:

```dart
import 'package:tekartik_jaspr_build/jaspr_screenshot.dart';

Future<void> main() async {
  await jasprSiteScreenshots(
    buildPath: 'build/jaspr',
    out: '.local/2026-10-20-site-screenshots',
    dark: true,
  );
}
```

Chosen pages and views, a script run in each page first:

```dart
import 'package:tekartik_jaspr_build/jaspr_screenshot.dart';

Future<void> main() async {
  await captureSiteScreenshots(
    root: 'build/jaspr',
    pages: [const SiteScreenshotPage('01_home_en', '/', lang: 'en')],
    out: '.local/shots',
    views: [
      screenshotMobile,
      const ScreenshotView('tablet', width: 820, height: 1180),
    ],
    where: (page, view) => !view.dark || page.lang == 'en',
    script: 'document.body.classList.add("demo")',
  );
}
```

Chrome is `CHROME_EXECUTABLE` (environment or the process_run user env),
else `google-chrome`/`chromium` on the path.

### Screens of a Flutter web app

A Flutter web build is served as a single page app (unknown paths serve
`index.html`), Chrome starts with `headlessChromeFlutterArguments`
(swiftshader, else CanvasKit stays white) and each capture waits for the
`flutter-view` and the tekartik_web_splash splash to go
(`flutterWebSplashHidden`), then `settle`. Each page is shown in its `lang`
(`navigator.languages`):

```dart
import 'package:tekartik_jaspr_build/jaspr_screenshot.dart';

Future<void> main() async {
  await captureFlutterWebScreenshots(
    root: 'build/web',
    pages: [
      const SiteScreenshotPage('01_home_en', '/', lang: 'en'),
      const SiteScreenshotPage('01_home_fr', '/', lang: 'fr'),
    ],
    out: '.local/app_shots',
  );
}
```

## Common mistakes

* `Address already in use ... port = 5567` during `jaspr build`: the site is
  still on jaspr 0.23 (fixed proxy port) and another build is running. Move
  it to 0.24 (free port), or run the builds one after the other.
* Every subpage reported with a broken relative script: the page lost its
  `<base href="/">` (jaspr writes it); relative links resolve against it.
* `deploy` throws "The last site build is for prod, not dev": build the
  flavor being deployed first.
* A page served in English to French browsers: it has no `hreflang="fr"`
  alternate, so no i18n copy was made.
* `StaticSiteServer` (and `jasprBuildFileOfPath`, which the check and the
  i18n copies use) serves only the files of its folder: a `..` segment, an
  encoded `/` or `\` in a segment (`..%2F`) or an invalid encoding is a 404
  (fixed 2026-11-12: `/..%2Fsecret.txt` read the file next to the folder).
  It listens on 127.0.0.1 only, for the time of the capture.
* Chrome crashed or the tab closed: every `CdpSession.call` (and `evaluate`,
  a capture) then throws a `CdpException('connection closed')`; before
  2026-11-12 a call after the close never completed and a capture hung.

## More

* Package README and CHANGELOG.
