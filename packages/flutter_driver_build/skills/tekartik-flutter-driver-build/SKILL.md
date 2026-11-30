---
name: tekartik-flutter-driver-build
description: >-
  Use when a Dart tool must drive a running Flutter app with flutter_driver
  through package:tekartik_flutter_driver_build: a scenario tool over the
  variants and platforms of an app (FlutterScenarioTool,
  FlutterScenarioVariant, FlutterScenarioSession, FlutterScenario: launch
  with flutter run --machine, hot reload, hot restart, restart), the driver
  of a web tab without VM service (CdpFlutterDriver, window.$flutterDriver
  through the DevTools protocol), several windows of one Chrome on the same
  web build (FlutterWebTabs: shared worker, IndexedDB, OPFS, BroadcastChannel
  between tabs), connectFlutterDriverMain, and the --chrome headless, virtual
  or visible and --web-port options.
---

# Driving a Flutter app from a tool with tekartik_flutter_driver_build

The app enables `enableFlutterDriverExtension()` behind a `--dart-define`
and gives its widgets ids (a `ValueKey`). The tool, a Dart script of a
support package, launches the app and drives it. `README.md` has a complete
example.

## Guidelines

* Dependencies: `tekartik_flutter_driver_build` (git, `app_build.dart`,
  `packages/flutter_driver_build`) and `flutter_driver` (`sdk: flutter`) in
  the support package: it then resolves with `flutter pub get` only.
  `FlutterRunMachine` and `flutterRunDevices()` alone are pure Dart, in
  `package:tekartik_flutter_build/flutter_run_machine.dart`.
* `enableFlutterDriverExtension()` must run before any
  `WidgetsFlutterBinding.ensureInitialized()`; its `handler` answers
  `requestData(message)`, the way to read the state of the app (its
  database) as JSON instead of reading the screen.
* A variant is one way to build the app: `FlutterScenarioVariant(name,
  platforms, webPort:, target:)` with its `dir`. A web variant has a fixed
  `webPort`: IndexedDB and OPFS are per origin, port included.
* The session (`FlutterScenarioSession`) owns `flutter run --machine` and
  the `FlutterDriver` (`flutterDriver`). Override `onConnected()` to wait
  for the app: it runs after the launch and after each hot restart (a new
  main isolate, the driver is connected again). A hot reload keeps the
  driver.
* A scenario (`FlutterScenario<S>`): `name`, `description`, `run(session)`;
  `session.step(...)` prints, `session.check(condition, message)` throws a
  `FlutterScenarioFailure`. `supports(platform)` skips it elsewhere,
  `needsApp => false` for one that starts its own browser.
* Several tabs: `var tabs = await session.startWebTabs()` (or
  `FlutterWebTabs.start(appDir:, dartDefines:, display:)`), `openTab('A')`,
  `tab.driver`, `tab.leave()`, `tab.load()`, `tabs.saveScreenshots(dir,
  prefix)`, `tabs.close()` in a `finally`.
* `FlutterScenarioTool(variants:, scenarios:, createSession:, prepare:,
  defaultVariant:).main(arguments)`: `-v`, `-d`, `-s`, `--list`,
  `--verbose`, `--chrome`, `--web-port`.

## Common mistakes

* flutter_driver `find.pageBack()` and `find.byTooltip()` only know the
  `flutter/material` widgets, not the `material_ui` ones: give the back
  button its own key.
* A second `flutter run` of the same web app (another terminal, the IDE):
  "Address already in use" on the fixed port, and both share
  `.dart_tool/chrome-device`. Wait for the other run; never kill it.
* Two tabs in one window: the one in the background does not draw and its
  commands hang. `FlutterWebTabs` opens windows and disables the
  throttling; do the same with a Chrome of your own.
* Attaching a second tab to `flutter run -d chrome`: it debugs one tab, in
  its own profile. Use `FlutterWebTabs` (a profile build served locally).
* On the VM service of the web (DWDS), `FlutterDriver.screenshot` is not
  available; `CdpFlutterDriver.screenshot` is (a png of the tab).
