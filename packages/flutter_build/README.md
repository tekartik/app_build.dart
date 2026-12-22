# tekartik_flutter_build

Build helpers for Flutter apps, from Dart `tool/` scripts and `dev_build`
console menus:

- a web app: `flutter build web` (`--wasm`, `--target`), the copy of
  `build/web` to a deploy folder, a local server, `flutter run -d chrome`,
  a deploy through a `WebAppDeployer`, the js and wasm size report;
- a check that a client build (web, apk, aab, ipa) holds none of the
  secrets of the server code;
- a desktop app installed as a global command (`dart install`), built from
  its sources on the first run;
- the tests of an app on a device of a target (android, ios, the host
  desktop), the device found or launched for the run.

Dart VM only (Linux, macOS, Windows): it runs the `flutter` command. The app
itself never imports it. The Firebase hosting variant is
`tekartik_firebase_build` (same repository).

## Getting started

A git dependency (not on pub.dev), a dev dependency of the app (a regular
one for the desktop launcher, which runs with the app dependencies):

```yaml
dev_dependencies:
  tekartik_flutter_build:
    git:
      url: https://github.com/tekartik/app_build.dart
      path: packages/flutter_build
```

Build the web app of the current folder and copy it to `deploy/web`:

```dart
// tool/build_web.dart
import 'package:tekartik_flutter_build/app_build.dart';

Future<void> main() async {
  var builder = FlutterWebAppBuilder(
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(wasm: true),
    ),
  );
  // flutter build web --wasm, then build/web copied to deploy/web.
  await builder.build();
}
```

The entry point is `lib/main_web.dart` when the app has one, `lib/main.dart`
otherwise (`FlutterWebAppBuildOptions.target` to choose).

## What to use

| Api | Does |
| --- | --- |
| `FlutterWebAppBuilder` | `buildOnly`, `build` (+ copy to `deployDir`), `serve`, `run`, `deploy`, `clean`, `reportJsSize` |
| `menuFlutterWebAppContent(builders:)` (`app_build_menu.dart`) | the menu items of one or several web builders |
| `buildFindSecrets`, `buildCheckNoSecrets` (`build_secrets.dart`) | searches a build folder, an apk, an aab or an ipa for `BuildSecret` values |
| `flutterWebAppsBuildSize`, `flutterWebBuildSizeWriteReport` | builds several apps and writes a markdown size report |
| `flutterAppLauncherMain`, `FlutterAppHostLauncher` (`app_launcher.dart`) | the desktop app as a global command, below |
| `flutterLinuxPackage` (`linux_package.dart`), `flutterWindowsPackage` (`windows_package.dart`) | the desktop release packaged for download, below |
| `innoSetupBuild`, `innoSetupScript` (`inno_setup.dart`) | a Windows installer of that package (Inno Setup 7), below |
| `flutterMacosPackage` (`macos_package.dart`) | the macOS release packaged for download: a `.zip` and a `.dmg`, below |
| `flutterDesktopPublishFiles` (`desktop_publish.dart`), `dart run tekartik_flutter_build:desktop_publish` | the files a desktop release publishes, listed (nothing published yet), below |
| `withFlutterTargetDevice`, `runFlutterDeviceTest` (`device_test.dart`) | the tests of an app on a device found or launched, below |
| `FlutterRunMachine`, `flutterRunDevices` (`flutter_run_machine.dart`) | an app run in debug and controlled by a tool: hot reload, hot restart, stop, below |

A web build failing when it holds a server secret
(`FlutterWebAppBuildOptions.secrets`, checked after each `buildOnly`):

```dart
import 'package:tekartik_flutter_build/app_build.dart';

// In practice the map comes from the server code holding the values.
var serverSecrets = {'apiKey': 'my-server-only-api-key'};

Future<void> main() async {
  var builder = FlutterWebAppBuilder(
    options: FlutterWebAppOptions(
      buildOptions: FlutterWebAppBuildOptions(
        secrets: BuildSecret.fromMap(serverSecrets),
      ),
    ),
  );
  // Throws a BuildSecretsFoundException before anything is copied.
  await builder.build();
  // An android build: await buildCheckNoSecrets(apkPath, secrets);
}
```

A value is searched as UTF-8, as the escaped literal dart2js writes (a
newline, a quote, a backslash, a non ASCII character), as Latin-1 and
UTF-16LE (the strings of an AOT snapshot). A value decrypted at run time is
not in the build as such: list what the code writes too.

## Desktop app as a global command

`package:tekartik_flutter_build/app_launcher.dart` turns a flutter desktop
app into a command installed with `dart install` or `dart pub global
activate`: `bin/<app>.dart` builds the release of the app sources
(`deploy/<platform>`) on the first run and launches it.

```dart
// bin/my_app.dart, with `executables: my_app:` in pubspec.yaml
import 'package:tekartik_flutter_build/app_launcher.dart';

Future<void> main(List<String> arguments) => flutterAppLauncherMain(
  arguments,
  packageName: 'my_app',
  appArgumentsUsage: '[folder]',
);
```

```bash
dart install "my_app@{path: $PWD}"     # or dart pub global activate --source path .
my_app .                  # the arguments go to the app
my_app -- --upgrade       # kill the running app, flutter pub upgrade, rebuild it, then run it
my_app -- --pub-upgrade   # same as --upgrade
my_app -- --kill          # kill the running app first, then run it
```

`--kill` and `--upgrade` kill the processes the app started too; an app
whose processes must outlive it (sessions held by `dtach`) passes `killTree:
false` to `flutterAppLauncherMain`: only the app is killed, as if closed.

`FlutterAppHostLauncher` builds (`build`) and runs (`run`,
`buildIfNeededAndRun`) the deployed release from `tool/` scripts, runs the
debug version (`runDebug`) and installs the command (`install`, `dart install
.` of the sources). `menuFlutterAppHostLauncherContent` (`app_build_menu.dart`)
adds these to a dev menu:

```dart
// tool/build_menu.dart
import 'package:tekartik_build_menu_flutter/app_build_menu.dart';
import 'package:tekartik_flutter_build/app_build_menu.dart'
    show menuFlutterAppHostLauncherContent;
import 'package:tekartik_flutter_build/app_launcher.dart';

var appLauncher = FlutterAppHostLauncher(packageName: 'my_app');

Future<void> main(List<String> arguments) async {
  mainMenuConsole(arguments, () {
    menuFlutterAppHostLauncherContent(
      launcher: appLauncher,
      runArguments: {'on the current folder': ['.']},
    );
    menuFlutterAppContent(builder: appLauncher.appBuilder);
  });
}
```

On macos the app is sandboxed (the flutter default) and cannot open a folder
given on the command line: `macosSandbox: false` (both
`flutterAppLauncherMain` and `FlutterAppHostLauncher`) disables the sandbox
in the entitlements of the (git ignored) `macos/` project before each build.

### The app icon, from one image

Put `img/app_icon.webp` (or `img/app_icon.png`) in the app package: one
square image, 1024 px, the picture filling it (clear corners when it has
rounded ones; rounded at 22.5 % of its width it gets the macOS shape).
Before each build the launcher makes the icons of the (git ignored) host
project from it, so they come back with a project created again:

- macOS: each file of `macos/Runner/Assets.xcassets/AppIcon.appiconset`,
  the picture at 824 of 1024 with the clear margin macOS icons have;
- Windows: `windows/runner/resources/app_icon.ico`, 16 to 256 px, the
  picture filling it;
- Linux: a linux project holds no icon, the desktop takes the one of a
  window from the menu entry named as its application id (the
  `APPLICATION_ID` of `linux/CMakeLists.txt`). So two files are written in
  the data folder of the user (`$XDG_DATA_HOME`, `~/.local/share`), outside
  the app: the icon, `icons/hicolor/256x256/apps/<application id>.png`, and
  the menu entry, `applications/<application id>.desktop` (the package
  name, the deployed release, that icon). A menu entry that is already
  there is replaced only when the launcher wrote it: one the app writes
  itself, or made by hand, is left as it is (give it `Icon=<application
  id>`). They stay when the app is deleted: remove them by hand.

In pure Dart (`package:image`), nothing to install on the host; the files
are written only when they change. On macOS and Windows a new image shows
after a rebuild (`my_app -- --upgrade`, or a version bump). On Linux the
launcher also puts the icon and the menu entry in place at each start that
does not build, when they are missing, older than the image or the release
moved (a few file stats when they are in place, the image is not read), the
`linux/` project created first when missing (an existing one is kept): a
release built before the app had an icon shows it from its next start.
Without the launcher: `flutterAppWriteIcons(appPath:, iconPath:,
platform:, linuxDataHome:, linuxDesktopEntry:)` and
`flutterAppLinuxIconsUpToDate(appPath:, linuxDataHome:,
linuxDesktopEntry:)` of `package:tekartik_flutter_build/app_icon.dart`.

The image can be kept with its drawing, `img/app_icon.svg` (square, any
size). After changing the drawing, make the image again and commit both:

```bash
dart run tekartik_flutter_build:app_icon   # in the app folder
```

It draws the svg at 1024 px into `img/app_icon.webp` (lossless;
`flutterAppIconFromSvg`), with a program of the host: `sips` on macOS (part
of the system), else `rsvg-convert` or `inkscape`. A build never draws the
svg: it reads the image, so it needs none of them.

## Linux packages for download

`package:tekartik_flutter_build/linux_package.dart` packages the release
bundle (`flutter build linux --release`,
`flutterLinuxReleaseBundleDir(projectDir)`) of a desktop app with
`flutterLinuxPackage(bundleDir:, info: FlutterLinuxPackageInfo(...),
outputDir:)`:

- `<name>-<version>-linux-<arch>.tar.gz`: the bundle (`app/`), the menu
  entry, the icon, `install.sh` (for the user: `~/.local/opt/<name>`,
  `~/.local/bin/<name>`, the menu entry; no root) and `uninstall.sh`;
- `<name>_<version>_<arch>.deb`: `/opt/<name>`, `/usr/bin/<name>`, the menu
  entry, the icon, the dependencies of the info (`apt install ./x.deb`).

Each with its size and SHA-256; folders 755 and files 644 whatever the
umask. Uses `tar` and `dpkg-deb`. A build runs on the glibc of the machine
that made it and newer.

## Windows package for download

`package:tekartik_flutter_build/windows_package.dart` packages the release
bundle (`flutter build windows --release`,
`flutterWindowsReleaseBundleDir(projectDir)`) of a desktop app with
`flutterWindowsPackage(bundleDir:, info: FlutterWindowsPackageInfo(name:,
version:, executable:), outputDir:)`:

- the folder `<name>-<version>-windows-<arch>`: the bundle (without the
  `.pdb`, `.lib` and `.exp` a build leaves) and the Visual C++ runtime
  libraries next to the executable (`msvcp140.dll`, `vcruntime140.dll`,
  `vcruntime140_1.dll`, from the redistributable folder of Visual Studio:
  `flutterWindowsRuntimeDir()`), so it runs on a machine without the
  Visual C++ redistributable. It is what an installer packs
  (`FlutterWindowsPackage.folder`);
- `<name>-<version>-windows-<arch>.zip`: that folder, with its size and
  SHA-256; unzipped anywhere, the executable runs.

`flutterWindowsFileVersion('1.2.3+4')` is `1.2.3.4`, the four numbers a
Windows file or installer version wants. Pure Dart but for the search of
the runtime (`runtimeDir:` elsewhere). Neither is signed: Windows
SmartScreen warns on the first run of what was downloaded.

## Windows installer

`package:tekartik_flutter_build/inno_setup.dart` makes the installer of
that folder with Inno Setup 7 (`winget install JRSoftware.InnoSetup.7`;
version 6 knows no `SetupArchitecture` and is never used):
`innoSetupBuild(InnoSetupInfo(appId:, name:, version:, fileVersion:,
publisher:, executable:, sourceDir: package.folder, outputDir:,
outputBaseName:))` writes its script (`innoSetupScript`, beside it as
`<outputBaseName>.iss`) and compiles it (`innoSetupCompiler()`: `ISCC.exe`
of Inno Setup 7 for all users or for the user, else on the PATH).

The installer is a 64-bit program for Windows 10 and later, for the user
(no administrator rights: `%LOCALAPPDATA%\Programs\<name>`; for all users
with `/ALLUSERS`), in English and French, with a start menu entry, an
optional desktop icon and its uninstaller. Run over a version installed,
it closes the app and replaces it: keep `appId` (a GUID) for ever.
`runValueName`: the value the app writes in the user's `Run` key when it
starts at login, removed by the uninstaller. Silent:
`setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART` (`/CURRENTUSER
/DIR=<folder>` to choose), `{app}\unins000.exe /VERYSILENT` to remove it.
The demo app builds, installs and removes one in CI
(`example/demo_flutter_app/tool/desktop_release.dart`).

## macOS packages for download

`package:tekartik_flutter_build/macos_package.dart` packages the app
bundle of the release build (`flutter build macos --release`,
`flutterMacosReleaseAppDir(projectDir, appName:)`, `appName` its
`PRODUCT_NAME`, the project name by default) with
`flutterMacosPackage(appDir:, info: FlutterMacosPackageInfo(name:,
displayName:, version:, appName:), outputDir:)`:

- `<name>-<version>-macos.zip`: the `.app` (`ditto`: its links,
  permissions and signature kept), unzipped anywhere;
- `<name>-<version>-macos.dmg`: a compressed disk image (`hdiutil`) of the
  `.app` and a link to `/Applications` to drag it to, `displayName` its
  volume.

Each with its size and SHA-256. macOS only. A universal app (arm64 and
x86_64) as Flutter builds it, not signed nor notarized beyond what the
build did: Gatekeeper asks before the first run of what was downloaded.

## The files to publish

`dart run tekartik_flutter_build:desktop_publish [folder]` lists the files
a desktop release publishes from a folder (`build/desktop_release` by
default; `flutterDesktopPublishFiles` of `desktop_publish.dart`), the ones of
the version of the app (its `pubspec.yaml`), not of a release made before: its
packages and installers, not its folders nor installer scripts, each with
its key (`flutterDesktopPublishKeyOf`: `setup.exe`, `zip`, `tar.gz`, `deb`,
`dmg`..., whatever the version in its name), size and SHA-256; in the
summary of a GitHub Actions run too (`GITHUB_STEP_SUMMARY`). It publishes
nothing yet; exit code 1 when there is no file.

## Tests on a device

`package:tekartik_flutter_build/device_test.dart` runs `flutter test` on a
device of a `FlutterDeviceTarget`:

- android: the online device or emulator, else an AVD launched then stopped
  (`withAndroidDevice` of tekartik_android_utils);
- ios (macOS hosts): the booted simulator, else the first iPhone of the
  latest runtime booted then shut down, shown in DeviceHub on Xcode 27+
  (`withIosSimulator` of tekartik_apple_build);
- linux, macos, windows: the host.

```dart
import 'package:tekartik_flutter_build/device_test.dart';

Future<void> main() async {
  var path = '.';
  for (var target in FlutterDeviceTarget.hostTargets) {
    await flutterCreatePlatformsIfMissing(path, [target.platform]);
    var result = await withFlutterTargetDevice(
      target,
      (device) => runFlutterDeviceTest(path, deviceId: device.id),
      options: const FlutterTargetDeviceOptions(noWindow: true),
    );
    print('${target.name}: ${result.summary}');
  }
}
```

One device serves several runs when they are in the same action. When no
device can be chosen (several AVDs and nothing online, an unknown
simulator) a `FlutterTargetDeviceException` holds the `candidates`; a UI
lists them (`listFlutterTargetDeviceCandidates`) and runs again with
`candidate.select(options)`.

`flutterCreatePlatformsIfMissing` keeps the `.metadata` and removes the
counter sample test `flutter create` adds to a project without tests. The
`flutter test -r json` output is parsed as it comes (`TestJsonSummary`:
passed, skipped, failed, the failures, `done` false on a build error).

## A debug run controlled by a tool

`package:tekartik_flutter_build/flutter_run_machine.dart` launches
`flutter run --machine` and talks to its daemon protocol (JSON lines on
stdin and stdout):

```dart
import 'package:tekartik_flutter_build/flutter_run_machine.dart';

var run = await FlutterRunMachine.start(
  appDir: 'my_app',
  deviceId: flutterHostDeviceId, // or one of flutterRunDevices()
  arguments: ['--dart-define=MY_APP_DRIVER=true'],
);
print(run.vmServiceUri); // ws://127.0.0.1:.../ws
await run.hotReload(); // the Dart state is kept
await run.hotRestart(); // main() runs again
await run.stop();
```

- `start` completes once the app is started, its first build included, and
  its VM service known (on the web the `app.debugPort` event comes after
  `app.started`). `verbose: true` prints the output of `flutter run` and of
  the app.
- `flutterRunDevices()` lists the connected devices with their platform
  (android, ios, macos, linux, windows, web).
- On the web pass a fixed `--web-port`: the storage of the browser is per
  origin, port included.
- Driving the app once launched (flutter_driver, several web tabs, a
  scenario tool) is in `tekartik_flutter_driver_build`, which needs the
  Flutter SDK to resolve.

## Pitfalls

- `deployDir` (`deploy/web` by default) is deleted then filled by each copy:
  never point it at a folder holding anything else.
- `run()` without a controller forwards stdin to `flutter run` and closes
  it when it exits: make it the last step of a script.
- A `BuildShellController` must be given its shell
  (`BuildShellController(shell: Shell(workingDirectory: path))`), every
  command runs through it.
- The size report counts the dart output only (not `canvaskit/`); a build
  made with `--source-maps` counts the `.part.js.map` files as parts.

The agent skills of this package: `skills/tekartik-flutter-build-web`,
`skills/tekartik-flutter-build-app-launcher` and
`skills/tekartik-flutter-build-device-test`.
