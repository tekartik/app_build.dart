import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_common_build/headless_chrome.dart';

import 'cdp_flutter_driver.dart';

/// A tab of [FlutterWebTabs] running the app, in its own window.
class FlutterWebTab {
  FlutterWebTab._(this.name, this.page, this._url);

  /// Name in the steps of a tool: A, B.
  final String name;

  /// The DevTools connection to the tab.
  final CdpSession page;
  final Uri _url;
  FlutterDriver? _driver;

  /// The flutter_driver of the app in the tab ([CdpFlutterDriver]).
  FlutterDriver get driver => _driver ?? (throw StateError('$name has no app'));

  /// A png of the tab.
  Future<List<int>> screenshot() async {
    var result = await page.call('Page.captureScreenshot', {'format': 'png'});
    return base64Decode(result['data'] as String);
  }

  /// Leaves the app (about:blank): its page is gone, with its dedicated
  /// worker if it had one.
  Future<void> leave() async {
    _driver = null;
    await page.call('Page.navigate', {'url': 'about:blank'});
    for (var i = 0; i < 100; i++) {
      try {
        if (await page.evaluate('location.href') == 'about:blank') {
          return;
        }
      } on CdpException {
        // Navigating.
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw TimeoutException('$name did not leave the app');
  }

  /// Loads the app (again), its [driver] is ready when it completes.
  Future<void> load() async {
    // From a blank page: the driver found is the one of the new document.
    await leave();
    await page.call('Page.navigate', {'url': '$_url'});
    _driver = await CdpFlutterDriver.connect(page);
  }
}

/// The web build of a flutter app served to several tabs of one Chrome,
/// each in its own window and driven by flutter_driver through the DevTools
/// protocol ([CdpFlutterDriver]): what two tabs of a user share (a shared
/// worker, IndexedDB, OPFS, a BroadcastChannel).
///
/// `flutter run -d chrome` debugs a single tab, and each run has its own
/// Chrome profile. The app enables the flutter_driver extension
/// (`enableFlutterDriverExtension`), usually behind a `--dart-define`.
class FlutterWebTabs {
  FlutterWebTabs._(this._server, this._chrome);

  final StaticSiteServer _server;
  final DevToolsChrome _chrome;
  final _tabs = <FlutterWebTab>[];

  /// The tabs opened, in order.
  List<FlutterWebTab> get tabs => List.unmodifiable(_tabs);

  static const _windowWidth = 640;
  static const _windowHeight = 800;

  /// Builds the web app of [appDir] (`flutter build web --profile`, with
  /// [dartDefines] as `NAME=value` and the entry point [target] when not
  /// `lib/main.dart`) in `build/<buildName>`, serves it on a free port and
  /// starts Chrome shown as [display]. [verbose] shows the build output.
  static Future<FlutterWebTabs> start({
    required String appDir,
    String? target,
    List<String> dartDefines = const [],
    String buildName = 'web_tabs',
    ChromeDisplay display = ChromeDisplay.headless,
    bool verbose = false,
  }) async {
    var out = join('build', buildName);
    await Shell(
      workingDirectory: appDir,
      verbose: verbose,
    ).runExecutableArguments('flutter', [
      'build',
      'web',
      '--profile',
      for (var define in dartDefines) '--dart-define=$define',
      if (target != null) ...['-t', target],
      '-o',
      out,
    ]);
    return serve(join(appDir, out), display: display);
  }

  /// Serves the web build in [buildDir] on a free port and starts Chrome
  /// shown as [display].
  static Future<FlutterWebTabs> serve(
    String buildDir, {
    ChromeDisplay display = ChromeDisplay.headless,
  }) async {
    var server = await StaticSiteServer.start(buildDir);
    try {
      var chrome = await DevToolsChrome.start(
        display: display,
        width: _windowWidth,
        height: _windowHeight,
        arguments: [
          // Both windows keep drawing, whichever has the focus.
          '--disable-background-timer-throttling',
          '--disable-backgrounding-occluded-windows',
          '--disable-renderer-backgrounding',
          // CanvasKit without a GPU.
          if (display != ChromeDisplay.visible) ...[
            '--use-angle=swiftshader',
            '--enable-unsafe-swiftshader',
          ],
        ],
      );
      return FlutterWebTabs._(server, chrome);
    } catch (_) {
      await server.close();
      rethrow;
    }
  }

  /// Opens the app in a new window named [name], next to the previous ones;
  /// its driver is ready when it completes.
  Future<FlutterWebTab> openTab(String name) async {
    var page = _tabs.isEmpty
        ? await _chrome.openPage()
        : await _chrome.newPage(newWindow: true);
    try {
      var window = await page.call('Browser.getWindowForTarget');
      await page.call('Browser.setWindowBounds', {
        'windowId': window['windowId'],
        'bounds': {
          'left': _tabs.length * _windowWidth,
          'top': 0,
          'width': _windowWidth,
          'height': _windowHeight,
        },
      });
    } on CdpException {
      // No window to place (headless).
    }
    var tab = FlutterWebTab._(name, page, _server.uri);
    _tabs.add(tab);
    await tab.load();
    return tab;
  }

  /// Saves a png of each tab as `<prefix>_tab_<name>.png` in [dir] (after a
  /// failure), returns the files written; a tab that cannot answer is left
  /// out.
  Future<List<String>> saveScreenshots(String dir, String prefix) async {
    var paths = <String>[];
    for (var tab in _tabs) {
      var path = join(dir, '${prefix}_tab_${tab.name}.png');
      try {
        var bytes = await tab.screenshot().timeout(const Duration(seconds: 10));
        var file = File(path);
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(bytes);
        paths.add(path);
      } catch (_) {
        // Frozen or closed.
      }
    }
    return paths;
  }

  /// Stops Chrome and the server.
  Future<void> close() async {
    try {
      await _chrome.close();
    } finally {
      await _server.close();
    }
  }
}
