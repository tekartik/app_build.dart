---
name: tekartik-flutter-build-web
description: >-
  Use when a Dart tool/ script, dev menu or CI step must build a Flutter web
  app (flutter build web, --wasm, --target), copy the build to a deploy
  folder, serve it locally, run it in Chrome, report or compare the js and
  wasm size of one or several apps (markdown report) or deploy it with a
  WebAppDeployer, with package:tekartik_flutter_build:
  FlutterWebAppBuilder (build, buildOnly, buildToDeploy, serve, run, deploy,
  buildAndServe, buildAndDeploy, clean, reportJsSize, readBuildSize,
  generateVersion, bumpVersion), FlutterWebAppOptions,
  FlutterWebAppBuildOptions, FlutterWebRenderer, flutterWebAppClean,
  FlutterWebBuildSize, flutterWebAppsBuildSize,
  flutterWebBuildSizeMarkdownTable, flutterWebBuildSizeWriteReport,
  BuildShellController, the
  menuFlutterWebAppBuilderContent / menuFlutterWebAppContent dev menu items
  and the build/web/deploy.yaml copy rules.
---

# tekartik_flutter_build: build, serve and deploy a Flutter web app

`package:tekartik_flutter_build/app_build.dart` wraps the `flutter` command
line for the web target in a `FlutterWebAppBuilder`: `flutter build web`
(with `--wasm`/`--target`), copy of `build/web` to a deploy folder honouring
an optional `deploy.yaml`, a local `dhttpd` server, `flutter run -d chrome`,
and deployment through a pluggable `WebAppDeployer`. `app_build_menu.dart`
adds the `dev_build` console menu items on top of it. Dart VM only; the
firebase hosting variant lives in `tekartik_firebase_build`.

## Guidelines

### Setup

* Dependency (git, not on pub.dev), a dev dependency of the flutter app or a
  dependency of a separate `*_tools` package:
  ```yaml
  dev_dependencies:
    tekartik_flutter_build:
      git:
        url: https://github.com/tekartik/app_build.dart
        path: packages/flutter_build
  ```
  Declare `tekartik_web_publish` (same repo, `path: packages/web_publish`)
  too when you name a `WebAppDeployer`, and `dev_build` for the menus.
* Imports: `package:tekartik_flutter_build/app_build.dart` exports
  `FlutterWebAppBuilder`, `FlutterWebAppOptions`,
  `FlutterWebAppBuildOptions`, `FlutterWebRenderer`, `flutterWebAppClean`,
  the build size API (`FlutterWebBuildSize`, `FlutterWebBuildFile`,
  `flutterWebAppsBuildSize`, `flutterWebBuildSizeMarkdownTable`,
  `flutterWebBuildSizeMarkdownReport`, `flutterWebBuildSizeWriteReport`)
  `BuildShellController` and re-exports `CommonAppBuilder`/
  `CommonAppBuilderExt` of `tekartik_common_build`.
  `package:tekartik_flutter_build/app_build_menu.dart` re-exports it and
  adds `menuFlutterWebAppBuilderContent` and `menuFlutterWebAppContent`.
* Needs the `flutter` command on the PATH (`isFlutterSupportedSync` from
  `package:process_run/shell.dart` tells) and, for `serve`, `dart pub
  global` access to activate `dhttpd`.

### Options

* `FlutterWebAppOptions({path, deployDir, webPort, buildOptions})`: `path`
  is the flutter app folder (default `'.'`, stored absolute and
  normalized); `deployDir` (default `deploy/web`, `webAppDeployDirDefault`)
  is where `build/web` is copied, relative to `path` unless absolute;
  `webPort` (default 8080, `webAppServeWebPortDefault`) is used by `run` and
  `serve`, fix it so that the browser keeps the same origin, hence its local
  data, from one run to the next. `copyWith(path:, deployDir:, webPort:,
  buildOptions:)` derives a variant.
* `FlutterWebAppBuildOptions({renderer, wasm, target, secrets})`: `wasm:
  true` adds `--wasm` (build and run); `target` is the entry point passed as
  `--target` (`lib/main_prod.dart`); when null, `lib/main_web.dart` if the
  project has one, `lib/main.dart` otherwise (`builder.entryPoint`,
  `flutterWebAppEntryPoint(path)`, also used by `flutterWebAppBuild`).
  `secrets` (`List<BuildSecret>`, `package:tekartik_flutter_build/build_secrets.dart`)
  makes every `buildOnly()` fail with a `BuildSecretsFoundException` when
  `build/web` contains one of the values, before any copy or deploy
  (`builder.checkNoSecrets()` checks the last build; `buildFindSecrets` /
  `buildCheckNoSecrets` also search an apk, an aab or an ipa). A value is
  searched as UTF-8, as the escaped string literal dart2js writes (a value
  holding a newline, a quote, a backslash or a non ASCII character: `\n`,
  `\"`, `\\`, `\xe9`...), as Latin-1 and as UTF-16LE (the one and two
  byte strings of an AOT snapshot). Build the list from the code that holds
  the values (`BuildSecret.fromMap`), list what the code writes (encrypted
  literals and their password), not only the decrypted values. `renderer`
  (`FlutterWebRenderer.canvasKit`; `html` is deprecated) is accepted for
  compatibility but no longer passed to flutter, which dropped
  `--web-renderer`. `copyWith(renderer:, wasm:, target:)` derives a variant
  (`buildOptions.copyWith(wasm: true)` to run the same entry point as wasm).
* `FlutterWebAppBuilder({options, deployer, controller, target})`: `target`
  is a free label (`'dev'`, `'prod'`) used by the menus, not a flutter
  option; `deployer` is a `WebAppDeployer` (`tekartik_web_publish`:
  `SurgeWebAppDeployer` from `surge_web_publish.dart`, or the no-op
  `WebAppDeployer()`), without one `deploy()` throws `StateError`;
  `controller` is a `BuildShellController` whose `shell` runs the commands.
  `copyWith(controller:)` keeps the rest.

### Building, serving, deploying

* `buildOnly()`: `generateVersionIfNeeded()` (rewrites `lib/src/version.dart`
  only if it already exists, see `tekartik_common_build`), then
  `flutter build web [--wasm] [--target x] [--no-pub]` (`--no-pub` when
  `hasPubGetRun()`, workspace aware), then `reportJsSize()`.
* `reportJsSize()` prints the last build size, raw and gzipped:
  `main.dart.js (1.808 MB, gzip 549.423 KB)` (plus `, N parts` with
  deferred parts) and, for a `--wasm` build, `main.dart.wasm (1.469 MB,
  gzip 559.609 KB, with main.dart.mjs)`; `<name>: not built` without a
  build. `readBuildSize({buildDuration})` returns it as a
  `FlutterWebBuildSize` instead.
* `build()`: `buildOnly()` then the copy to `deployDir`, also available
  alone as `buildToDeploy()`: when `build/web/deploy.yaml` exists its
  `files:`/`exclude:` rules (`fsDeploy` of `tekartik_deploy`) select what is
  copied, else the whole `build/web`; symlinks are never created. Put
  `deploy.yaml` in the app `web/` folder, flutter copies it to `build/web`.
  A build that serves its own engine (`"useLocalCanvasKit":true` in its
  `flutter_bootstrap.js`: `--no-web-resources-cdn`, the default) also gets
  its `canvaskit/` copied when the `deploy.yaml` left it out (a list
  written when the engine came from the CDN deployed an app stuck on its
  splash screen): `flutterWebDeployLocalEngine({buildFolder, deployDir})`,
  `flutterWebBuildUsesLocalEngine(buildFolder)`; a `deploy.yaml` listing
  part of `canvaskit/` is kept as listed.
  `hasDeployYamlFile()` tells whether the built tree carries one. The copy
  throws `StateError('Missing build folder ...')` before any build.
* `serve()`: activates `dhttpd` if needed then serves `deployDir` on
  `webPort` with `Cross-Origin-Embedder-Policy: credentialless` and
  `Cross-Origin-Opener-Policy: same-origin` headers (needed for wasm and
  multi-threading), blocks until killed. `buildAndServe()` and
  `buildAndDeploy()` chain `build()` with `serve()`/`deploy()`.
* `run({args, interactive})`: `flutter run -d chrome --web-port <webPort>
  [--wasm] [--target x] [--no-pub] <args>` on the source, `--wasm` and
  `--target` from `buildOptions`, `args` appended (`['--release']`,
  `['-t', 'lib/main_local.dart']`), blocks until `flutter run` exits.
  Without a `controller` (or with `interactive: true`) stdin is forwarded so
  that the `flutter run` keys work (`r` hot reload, `R` hot restart, `q`
  quit) through `sharedStdIn`, terminated when `flutter run` exits so that
  the script exits too: make `run()` the last step, nothing reads stdin
  afterwards. With a `controller` (the menus own stdin) or `interactive:
  false` the command runs without stdin and `controller.cancel()` kills it;
  a menu item calling `run()` on a builder without controller must pass
  `interactive: false` or the shared stdin throws `Subscriber already
  listening`.
* `deploy()`: `deployer.deploy(path: <absolute deployDir>)`.
* `clean()` / `flutterWebAppClean(directory)`: `flutter clean`.
* Versioning (from `CommonAppBuilderExt`): `generateVersion()`,
  `generateVersionIfNeeded()`, `bumpVersion(patch:, minor:, major:, ext:)`
  (defaults to patch plus build number for apps) act on `options.path`.
* Cancelling: `BuildShellController(shell: Shell(workingDirectory: path))`
  and `builder.copyWith(controller: controller)`; `controller.cancel()`
  sends SIGKILL to the running `flutter`/`dhttpd` process. `controller.shell`
  throws until a shell was set. One controller per builder.
* Every step runs a shell and throws `ShellException` on failure; the
  flutter output goes to stdout as it happens.

### Build size

* `FlutterWebBuildSize.read(path, {name, buildDuration})` reads `build/web`
  of the app at `path` (no build): `jsFiles` (`main.dart.js` first, then its
  deferred parts `main.dart.js_*.part.js`), `wasmFiles` (`main.dart.wasm`
  first, deferred `.wasm` parts, the `main.dart.mjs` loader last, empty
  without `--wasm`), each a `FlutterWebBuildFile` (`name` relative to
  `build/web`, `size`, `gzipSize`). Totals: `jsSize`, `jsGzipSize`,
  `wasmSize`, `wasmGzipSize` (loader included), `jsPartCount`; flags
  `isBuilt`, `hasWasm`. `name` defaults to the app folder name.
* Only the dart output is counted: the engine (`canvaskit/`, `skwasm`) is
  the same for every app. A build made with `--source-maps` (not the
  builder's) has `main.dart.js_<n>.part.js.map` files, counted as parts. A `--wasm` build still has `main.dart.js`, the
  fallback of browsers without wasm GC. `flutter build web` clears
  `build/web`, so a later non-wasm build leaves no stale wasm.
* `flutterWebAppsBuildSize(paths, {build: true, buildOptions})` builds each
  app in turn (`buildOnly()`, timed) then reads its size; `build: false`
  only reads the last builds. A failing build throws and stops the run.
* `flutterWebBuildSizeMarkdownTable(sizes)`: one row per app, columns
  `app | js | js gzip | js parts` plus `wasm | wasm gzip` when a build has
  wasm and `build` (seconds) when a duration is known; `not built` rows.
  `flutterWebBuildSizeMarkdownReport(sizes, {title, now})` adds a `# title`
  and the date. `flutterWebBuildSizeWriteReport(sizes, dir:, name:, title:,
  now:)` writes it to `<dir>/<name>_YYYY_MM_DD.md` (default name
  `build_web_size_report`), replacing the same day report, and returns the
  file.

### Dev menu

* In a `tool/build_menu.dart`, `mainMenuConsole(arguments, () { ... })` from
  `package:dev_build/menu/menu_io.dart` then
  `menuFlutterWebAppBuilderContent(builder: builder)` registers the items
  `cancel current build/server`, `build and deploy` (only with a deployer),
  `build`, `build only (no copy to deploy)`, `run` (not interactive, the
  menu keeps stdin), `serve`, `deploy` (with a deployer), `build and
  serve`, `clean`, `generateVersion`, `bumpVersion`, `Js size`; each action
  cancels the previous one first.
* `menuFlutterWebAppContent(builders: [...])`: one builder gives the items
  directly; two or more give a `target <target>` submenu each plus an `all`
  submenu (`build`, `build and deploy`, `deploy`, `clean` over every
  builder). Give each builder a distinct `target`.
* `dart run tool/build_menu.dart` shows the menu; `dart run
  tool/build_menu.dart <item number or cmd>` runs one item and exits, handy
  in CI.

### Testing

* The package test creates a throw-away app with `flutter create --platforms
  web` under `.dart_tool/` and calls `buildOnly()` (canvasKit and wasm),
  skipped when flutter is missing (`skip: !isFlutterSupportedSync`) with a
  five minutes timeout. Do the same in your own tests; nothing here is
  mockable.

## Examples

### Build and serve locally

```dart
// tool/serve_web.dart — dart run tool/serve_web.dart
import 'package:tekartik_flutter_build/app_build.dart';

Future<void> main() async {
  var builder = FlutterWebAppBuilder(
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(wasm: true),
      webPort: 8090,
    ),
  );
  // flutter build web --wasm, copy to deploy/web, dhttpd on :8090
  await builder.buildAndServe();
}
```

### Run in chrome, wasm, hot reload keys

```dart
// tool/run_web_wasm.dart — dart run tool/run_web_wasm.dart [flutter run args]
import 'package:tekartik_flutter_build/app_build.dart';

Future<void> main(List<String> args) async {
  var builder = FlutterWebAppBuilder(
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(
        wasm: true,
        target: 'lib/main_dev.dart',
      ),
      // Same origin from one run to the next: the local data survives.
      webPort: 8063,
    ),
  );
  // flutter run -d chrome --web-port 8063 --wasm --target lib/main_dev.dart
  // then the arguments (`--release`); r/R/q keys work, the script ends when
  // flutter run quits.
  await builder.run(args: args);
}
```

### Two entry points, deployed to surge

```dart
import 'package:tekartik_flutter_build/app_build.dart';
import 'package:tekartik_web_publish/surge_web_publish.dart';

FlutterWebAppBuilder builderFor(String flavor, {required String domain}) {
  return FlutterWebAppBuilder(
    target: flavor,
    options: FlutterWebAppOptions(
      path: '.',
      deployDir: 'deploy/$flavor', // relative to the app folder
      buildOptions: FlutterWebAppBuildOptions(target: 'lib/main_$flavor.dart'),
    ),
    deployer: SurgeWebAppDeployer(
      options: SurgeWebAppDeployOptions(domain: domain),
    ),
  );
}

Future<void> main(List<String> args) async {
  var builder = args.contains('prod')
      ? builderFor('prod', domain: 'my-app.surge.sh')
      : builderFor('dev', domain: 'my-app-dev.surge.sh');
  await builder.buildAndDeploy();
}
```

### Dev menu with several targets

```dart
// tool/build_menu.dart — dart run tool/build_menu.dart
import 'package:dev_build/menu/menu_io.dart';
import 'package:tekartik_flutter_build/app_build_menu.dart';

Future<void> main(List<String> arguments) async {
  var dev = FlutterWebAppBuilder(
    target: 'dev',
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(target: 'lib/main_dev.dart'),
      deployDir: 'deploy/dev',
    ),
  );
  var prod = FlutterWebAppBuilder(
    target: 'prod',
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(
        target: 'lib/main_prod.dart',
        wasm: true,
      ),
      deployDir: 'deploy/prod',
    ),
  );
  mainMenuConsole(arguments, () {
    menuFlutterWebAppContent(builders: [dev, prod]);
    item('bump version', () => dev.bumpVersion());
  });
}
```

### Compare the web size of several apps

```dart
// tool/web_size.dart — dart run tool/web_size.dart [--wasm] [--no-build]
import 'package:tekartik_flutter_build/app_build.dart';

Future<void> main(List<String> arguments) async {
  var sizes = await flutterWebAppsBuildSize(
    ['../app_a', '../app_b'],
    build: !arguments.contains('--no-build'),
    buildOptions: FlutterWebAppBuildOptions(
      wasm: arguments.contains('--wasm'),
    ),
  );
  print(flutterWebBuildSizeMarkdownTable(sizes));
  // .local/web_size_2026_09_24.md
  var file = await flutterWebBuildSizeWriteReport(
    sizes,
    dir: '.local',
    name: 'web_size',
  );
  print('Report written to ${file.path}');
  for (var size in sizes.where((size) => size.hasWasm)) {
    print('${size.name}: wasm gzip ${size.wasmGzipSize} bytes');
  }
}
```

### Cancellable build in a custom flow

```dart
import 'dart:async';

import 'package:dev_build/shell.dart';
import 'package:tekartik_flutter_build/app_build_menu.dart';

Future<void> main() async {
  var controller = BuildShellController(shell: Shell(workingDirectory: '.'));
  var builder = FlutterWebAppBuilder().copyWith(controller: controller);
  // Kill the build after 10 minutes whatever happens.
  var timer = Timer(const Duration(minutes: 10), controller.cancel);
  try {
    await builder.build();
  } finally {
    timer.cancel();
  }
}
```

### Build test on a generated app

```dart
@TestOn('vm')
library;

import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';
import 'package:tekartik_flutter_build/app_build.dart';
import 'package:test/test.dart';

void main() {
  var path = join('.dart_tool', 'my_build_test', 'app1');
  group(
    'flutter web build',
    () {
      setUpAll(() async {
        if (!Directory(path).existsSync()) {
          Directory(path).createSync(recursive: true);
          await Shell(
            workingDirectory: path,
          ).run('flutter create --platforms web .');
        }
      });
      test('build wasm', () async {
        var builder = FlutterWebAppBuilder(
          options: FlutterWebAppOptions(
            path: path,
            buildOptions: FlutterWebAppBuildOptions(wasm: true),
          ),
        );
        await builder.buildOnly();
        expect(await builder.hasDeployYamlFile(), isFalse);
      });
    },
    skip: !isFlutterSupportedSync,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
```
