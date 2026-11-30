import 'dart:async';

import 'package:tekartik_app_io_launcher/launcher.dart'
    show findChromeExecutable;

import 'chrome_launcher.dart';
import 'headless_chrome.dart';
import 'virtual_display.dart';

/// How a [DevToolsChrome] shows its window.
enum ChromeDisplay {
  /// No window (`--headless=new`), as [HeadlessChrome].
  headless,

  /// A normal window on a private X display ([VirtualDisplay], Linux with
  /// Xvfb): a real Chrome window, never on the desktop.
  virtual,

  /// A normal window on the desktop, to watch a run or debug it.
  visible,
}

/// Chrome with its DevTools port open, in a temporary profile, without a
/// window, in a normal window on a [VirtualDisplay], or in a window on the
/// desktop ([ChromeDisplay]). Drive its pages with [CdpSession].
class DevToolsChrome {
  DevToolsChrome._(this._chrome, this.display, this.virtualDisplay);

  final ChromeProcess _chrome;

  /// How the window is shown.
  final ChromeDisplay display;

  /// The private X display of a [ChromeDisplay.virtual] Chrome, null
  /// otherwise.
  final VirtualDisplay? virtualDisplay;

  /// The DevTools port.
  int get port => _chrome.port;

  /// Starts Chrome ([executable], [findChromeExecutable] by default) shown
  /// as [display], its window (or headless page) [width] x [height], with
  /// [arguments] added to the defaults.
  ///
  /// [ChromeDisplay.virtual] starts a [VirtualDisplay] first and throws an
  /// [UnsupportedError] where it cannot ([VirtualDisplay.isSupported]).
  static Future<DevToolsChrome> start({
    ChromeDisplay display = ChromeDisplay.headless,
    String? executable,
    List<String> arguments = const [],
    int width = 1280,
    int height = 800,
  }) async {
    executable ??= findChromeExecutable();
    VirtualDisplay? virtualDisplay;
    Map<String, String>? environment;
    var displayArguments = <String>[];
    switch (display) {
      case ChromeDisplay.headless:
        displayArguments = ['--headless=new', '--hide-scrollbars'];
      case ChromeDisplay.virtual:
        virtualDisplay = await VirtualDisplay.start(
          width: width,
          height: height,
        );
        environment = virtualDisplay.environment();
        displayArguments = ['--ozone-platform=x11', '--window-position=0,0'];
      case ChromeDisplay.visible:
        break;
    }
    try {
      var chrome = await ChromeProcess.start(
        executable: executable,
        arguments: [
          ...displayArguments,
          '--window-size=$width,$height',
          ...arguments,
        ],
        environment: environment,
      );
      return DevToolsChrome._(chrome, display, virtualDisplay);
    } catch (_) {
      await virtualDisplay?.close();
      rethrow;
    }
  }

  /// The page Chrome opened (about:blank).
  Future<CdpSession> openPage() async {
    var page = (await _chrome.targets()).firstWhere(
      (target) => target['type'] == 'page',
    );
    return CdpSession.connect(page['webSocketDebuggerUrl'] as String);
  }

  /// Opens [url] in a new tab, or in a new window when [newWindow]: a tab in
  /// the background does not draw (no animation frame), two windows both do.
  Future<CdpSession> newPage({
    String url = 'about:blank',
    bool newWindow = false,
  }) async {
    var browser = await CdpSession.connect(await _chrome.browserWebSocketUrl());
    String targetId;
    try {
      targetId =
          (await browser.call('Target.createTarget', {
                'url': url,
                'newWindow': newWindow,
              }))['targetId']
              as String;
    } finally {
      unawaited(browser.close());
    }
    var page = (await _chrome.targets()).firstWhere(
      (target) => target['id'] == targetId,
    );
    return CdpSession.connect(page['webSocketDebuggerUrl'] as String);
  }

  /// Stops Chrome, deletes its profile, then stops its [virtualDisplay].
  Future<void> close() async {
    try {
      await _chrome.close();
    } finally {
      await virtualDisplay?.close();
    }
  }
}
