import 'dart:async';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:tekartik_common_build/headless_chrome.dart' show ChromeDisplay;
import 'package:tekartik_flutter_build/flutter_run_machine.dart';

import 'flutter_web_tabs.dart';
import 'vm_flutter_driver.dart';

/// A flutter app a scenario tool runs: one way to build the same app (an
/// implementation, an entry point). Extend it with what the scenarios of
/// the app need to know.
abstract class FlutterScenarioVariant {
  /// Name used on the command line.
  final String name;

  /// Supported platforms, as `flutter create --platforms` names them
  /// (android, ios, macos, linux, windows, web).
  final Set<String> platforms;

  /// Fixed port of the web app: the storage of a browser is per origin, port
  /// included, a random port would lose the data at each launch.
  final int? webPort;

  /// Entry point (`flutter run -t`), `lib/main.dart` when null.
  final String? target;

  /// The [platforms] where it only runs when asked by its name: `all`
  /// leaves it out there (a combination that works without being worth
  /// every run).
  final Set<String> onRequestPlatforms;

  /// Variant [name] for [platforms].
  const FlutterScenarioVariant(
    this.name,
    this.platforms, {
    this.webPort,
    this.target,
    this.onRequestPlatforms = const {},
  });

  /// The app package folder.
  String get dir;

  /// Extra `flutter create` arguments when a platform folder is missing
  /// (`--org com.example`).
  List<String> get createArguments => const [];

  @override
  String toString() => name;
}

/// The options of a scenario run, from the command line.
class FlutterScenarioOptions {
  /// Shows the output of `flutter run`, of the app and of the builds.
  final bool verbose;

  /// How the scenarios starting their own Chrome show it.
  final ChromeDisplay chromeDisplay;

  /// Port of the web app, the one of the variant when null.
  final int? webPort;

  /// Folder of the screenshots taken when a scenario fails.
  final String failuresDir;

  /// Options, quiet and headless by default.
  const FlutterScenarioOptions({
    this.verbose = false,
    this.chromeDisplay = ChromeDisplay.headless,
    this.webPort,
    this.failuresDir = '.local/scenario_failures',
  });
}

/// A failed check of a scenario.
class FlutterScenarioFailure implements Exception {
  /// What failed.
  final String message;

  /// Failure [message].
  FlutterScenarioFailure(this.message);

  @override
  String toString() => 'Check failed: $message';
}

/// The app of a variant on a device, for the scenarios: launched in debug
/// by `flutter run --machine` and driven by flutter_driver, hot reloaded,
/// hot restarted and restarted on request.
///
/// Extend it with the driver of the app (its widget ids, its state) and
/// [onConnected].
class FlutterScenarioSession {
  /// Variant.
  final FlutterScenarioVariant variant;

  /// Device.
  final FlutterRunDevice device;

  /// Options of the run.
  final FlutterScenarioOptions options;

  /// The `--dart-define` values of the app (`NAME=value`), the one enabling
  /// its flutter_driver extension among them.
  final List<String> dartDefines;

  FlutterRunMachine? _run;
  FlutterDriver? _driver;

  /// Session of [variant] on [device], not launched yet.
  FlutterScenarioSession(
    this.variant,
    this.device, {
    this.options = const FlutterScenarioOptions(),
    this.dartDefines = const [],
  });

  /// True once the app is launched.
  bool get launched => _run != null;

  /// The flutter_driver of the running app.
  FlutterDriver get flutterDriver =>
      _driver ?? (throw StateError('not launched'));

  /// Prints a step.
  void step(String message) => stdout.writeln('    $message');

  /// Throws a [FlutterScenarioFailure] unless [condition].
  void check(bool condition, String message) {
    if (!condition) {
      throw FlutterScenarioFailure(message);
    }
    step('ok: $message');
  }

  /// Launches the app (debug) and connects its driver.
  Future<void> launch() async {
    step('launch (flutter run -d ${device.id})');
    var webPort = options.webPort ?? variant.webPort;
    _run = await FlutterRunMachine.start(
      appDir: variant.dir,
      deviceId: device.id,
      arguments: [
        for (var define in dartDefines) '--dart-define=$define',
        if (device.platform == 'web' && webPort != null) '--web-port=$webPort',
        if (variant.target case var target?) ...['-t', target],
      ],
      verbose: options.verbose,
    );
    await _connect();
  }

  Future<void> _connect() async {
    _driver = await connectFlutterDriverMain(_run!.vmServiceUri);
    await onConnected();
  }

  /// Called each time [flutterDriver] is connected to a new run of the app
  /// (launch, hot restart): to wait until the app is ready. Nothing by
  /// default.
  Future<void> onConnected() async {}

  Future<void> _closeDriver() async {
    try {
      await _driver?.close();
    } catch (_) {
      // The isolate might be gone (restart).
    }
    _driver = null;
  }

  /// Hot reload: the app keeps running, with its state and the same driver
  /// connection.
  Future<void> hotReload() async {
    step('hot reload');
    await _run!.hotReload();
  }

  /// Hot restart, then reconnects to the new main isolate.
  Future<void> hotRestart() async {
    step('hot restart');
    await _closeDriver();
    await _run!.hotRestart();
    await _connect();
  }

  /// Stops and launches the app again.
  Future<void> restart() async {
    step('restart (stop and launch)');
    await stop();
    await launch();
  }

  /// Saves a screenshot of the app (png) in [path], for a failure. Nothing
  /// when the app is not launched.
  Future<void> screenshot(String path) async {
    var driver = _driver;
    if (driver == null) {
      return;
    }
    try {
      var bytes = await driver.screenshot();
      var file = File(path);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(bytes);
      step('screenshot: $path');
    } catch (e) {
      step('no screenshot: $e');
    }
  }

  /// Stops the app.
  Future<void> stop() async {
    await _closeDriver();
    await _run?.stop();
    _run = null;
  }

  /// Builds the web app of the variant and serves it to the windows of one
  /// Chrome, shown as the options say: for a scenario of several tabs, which
  /// does not use the launched app.
  Future<FlutterWebTabs> startWebTabs() {
    step('flutter build web --profile, Chrome ${options.chromeDisplay.name}');
    return FlutterWebTabs.start(
      appDir: variant.dir,
      target: variant.target,
      dartDefines: dartDefines,
      buildName: 'scenario_tabs_${variant.name}',
      display: options.chromeDisplay,
      verbose: options.verbose,
    );
  }
}

/// A scenario run on a session of type [S].
abstract class FlutterScenario<S extends FlutterScenarioSession> {
  /// Name used on the command line.
  String get name;

  /// What it checks.
  String get description;

  /// True when it drives the app launched by the session (`flutter run`),
  /// false when it starts its own browser.
  bool get needsApp => true;

  /// Whether it runs on [platform] (android, linux, web...).
  bool supports(String platform) => true;

  /// Runs it.
  Future<void> run(S session);
}
