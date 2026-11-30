/// Drives a flutter app from a Dart tool with flutter_driver, the app
/// enabling the driver extension (`enableFlutterDriverExtension`):
///
/// - [connectFlutterDriverMain]: the driver of an app launched by
///   `flutter run --machine` (`FlutterRunMachine` of
///   `tekartik_flutter_build`), through its VM service;
/// - [CdpFlutterDriver]: the driver of a web app in a Chrome tab, through
///   the DevTools protocol (no VM service), and [FlutterWebTabs]: a web build
///   served to several windows of one Chrome;
/// - [FlutterScenarioTool]: a command line running scenarios
///   ([FlutterScenario]) on the variants of an app
///   ([FlutterScenarioVariant]), with hot reload, hot restart and restart
///   ([FlutterScenarioSession]).
///
/// io only, the app itself never imports it.
library;

// The types of the options and of the session.
export 'package:tekartik_common_build/headless_chrome.dart' show ChromeDisplay;
export 'package:tekartik_flutter_build/flutter_run_machine.dart'
    show FlutterRunDevice;

export 'src/cdp_flutter_driver.dart' show CdpFlutterDriver;
export 'src/flutter_scenario.dart'
    show
        FlutterScenario,
        FlutterScenarioFailure,
        FlutterScenarioOptions,
        FlutterScenarioSession,
        FlutterScenarioVariant;
export 'src/flutter_scenario_tool.dart' show FlutterScenarioTool;
export 'src/flutter_web_tabs.dart' show FlutterWebTab, FlutterWebTabs;
export 'src/vm_flutter_driver.dart' show connectFlutterDriverMain;
