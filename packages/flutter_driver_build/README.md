# tekartik_flutter_driver_build

Drives a flutter app from a Dart tool with flutter_driver: the same checks
on every platform of an app, with hot reload, hot restart and restart, and
on the web several windows of one Chrome.

The app enables the driver extension (`enableFlutterDriverExtension()`,
usually behind a `--dart-define`), the tool never ships with it. It needs the
Flutter SDK to resolve (`flutter_driver`), which is why it is not part of
`tekartik_flutter_build`.

```yaml
dev_dependencies:
  tekartik_flutter_driver_build:
    git:
      url: https://github.com/tekartik/app_build.dart
      path: packages/flutter_driver_build
```

| Api | Does |
| --- | --- |
| `connectFlutterDriverMain(vmServiceUri)` | the `FlutterDriver` of an app launched by `flutter run --machine` (`FlutterRunMachine` of `tekartik_flutter_build`), on its `main` isolate |
| `CdpFlutterDriver.connect(page)` | the `FlutterDriver` of a web app in a Chrome tab, through the DevTools protocol (`CdpSession` of `tekartik_common_build`): no VM service, any build with the extension |
| `FlutterWebTabs` | `flutter build web --profile`, a local server and the app in several windows of one Chrome (`DevToolsChrome`: headless, on a virtual display or on the desktop), each with its driver |
| `FlutterScenarioVariant`, `FlutterScenarioSession`, `FlutterScenario`, `FlutterScenarioTool` | a command line running scenarios on the variants of an app |

## A web tab driven without a VM service

On the web, the driver extension registers `window.$flutterDriver(command)`
and leaves its answer in `window.$flutterDriverResult` (what `flutter drive`
uses through WebDriver). `CdpFlutterDriver` calls it through the DevTools
protocol, so the usual `FlutterDriver` api works in any tab: `tap`,
`waitFor`, `enterText`, `requestData`, and `screenshot` (a png of the tab).

```dart
var tabs = await FlutterWebTabs.start(
  appDir: 'my_app',
  dartDefines: ['MY_APP_DRIVER=true'],
  display: ChromeDisplay.headless,
);
try {
  var a = await tabs.openTab('A');
  var b = await tabs.openTab('B');
  await a.driver.tap(find.byValueKey('add'));
  await b.driver.waitFor(find.byValueKey('item_1'));
} finally {
  await tabs.close();
}
```

`flutter run -d chrome` debugs a single tab and each run has its own Chrome
profile: two tabs of a user (a shared worker, IndexedDB, OPFS, a
`BroadcastChannel`) need one Chrome. Each tab is its own window, and Chrome
runs without background throttling: a tab in the background does not draw,
so its driver commands would never complete. `tab.leave()` and `tab.load()`
leave and load the app again.

## A scenario tool

```dart
class MyVariant extends FlutterScenarioVariant {
  // onRequestPlatforms: the platforms where `-v all` leaves the variant out,
  // it runs there when named.
  const MyVariant(
    super.name,
    super.platforms, {
    super.webPort,
    super.target,
    super.onRequestPlatforms,
  });

  @override
  String get dir => join('..', 'my_app');
}

class MySession extends FlutterScenarioSession {
  MySession(super.variant, super.device, FlutterScenarioOptions options)
    : super(options: options, dartDefines: const ['MY_APP_DRIVER=true']);

  /// Each time the driver is connected: launch, hot restart.
  @override
  Future<void> onConnected() =>
      flutterDriver.waitFor(find.byValueKey('home'));
}

class HotRestartScenario extends FlutterScenario<MySession> {
  @override
  String get name => 'hot-restart';

  @override
  String get description => 'the data is kept by a hot restart';

  @override
  Future<void> run(MySession session) async {
    await session.flutterDriver.tap(find.byValueKey('add'));
    await session.hotRestart();
    session.check(
      await session.flutterDriver.requestData('count') == '1',
      'item kept',
    );
  }
}

Future<void> main(List<String> arguments) => FlutterScenarioTool(
  variants: const [MyVariant('app', {'linux', 'android', 'web'}, webPort: 8761)],
  scenarios: [HotRestartScenario()],
  createSession: MySession.new,
).main(arguments);
```

```bash
dart run tool/scenario_run.dart --list
dart run tool/scenario_run.dart -d chrome -s hot-restart --verbose
dart run tool/scenario_run.dart -v all -d emulator-5554
```

- The session launches the app with `flutter run --machine` on the first
  scenario needing it (`needsApp`), with the `--dart-define`s, the fixed
  `--web-port` of the variant on the web (the storage of a browser is per
  origin, port included) and its entry point. `hotReload()`, `hotRestart()`,
  `restart()` (stop and launch).
- A scenario starting its own browser (`needsApp` false,
  `session.startWebTabs()`) runs with the app stopped: one build at a time in
  the project.
- The missing platform folder of the app is created first
  (`flutterCreatePlatformsIfMissing`, `createArguments` of the variant),
  then `prepare` runs (binaries to set up).
- A failed scenario prints its error, saves a screenshot in
  `.local/scenario_failures` and gets a fresh app. The tool exits with 1.
- `--chrome headless|virtual|visible` chooses how `startWebTabs()` shows
  Chrome; `--web-port` replaces the port of the variant when another run
  uses it. Two runs of the same web app also share the Chrome profile
  Flutter keeps per project (`.dart_tool/chrome-device`): one at a time.

Used by the sqflite exp1 apps (`tekartik/sqflite_more`, `exp1/exp1_support`).
