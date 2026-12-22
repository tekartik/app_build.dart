/// Headless Chrome driven through the DevTools protocol ([HeadlessChrome],
/// [CdpSession]) and screenshots of a static site ([StaticSiteServer] serves
/// the build): the views (size, scale, phone, light or dark), full page
/// captures, and an optional script run in the page before the capture.
///
/// Chrome runs in a process_run [Shell]; the DevTools connection is a
/// dart:io [WebSocket].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:dev_build/shell.dart';
import 'package:tekartik_app_io_launcher/launcher.dart'
    show findChromeExecutable;

import 'chrome_launcher.dart';
import 'static_site_server.dart';

/// A browser window to capture a page in.
class ScreenshotView {
  /// The suffix of the file names: `desktop`, `mobile`...
  final String name;

  /// The width, in css pixels.
  final int width;

  /// The height of the window, in css pixels.
  final int height;

  /// The device pixel ratio.
  final num scale;

  /// A phone: the page's viewport meta tag applies, touch events.
  final bool mobile;

  /// `prefers-color-scheme: dark`.
  final bool dark;

  /// A window of [width] by [height] css pixels.
  const ScreenshotView(
    this.name, {
    required this.width,
    required this.height,
    this.scale = 1,
    this.mobile = false,
    this.dark = false,
  });
}

/// A laptop screen.
const screenshotDesktop = ScreenshotView('desktop', width: 1440, height: 900);

/// A phone (iPhone 12 to 15 size), at its pixel ratio.
const screenshotMobile = ScreenshotView(
  'mobile',
  width: 390,
  height: 844,
  scale: 2,
  mobile: true,
);

/// A laptop screen at night.
const screenshotDesktopDark = ScreenshotView(
  'desktop_dark',
  width: 1440,
  height: 900,
  dark: true,
);

/// A DevTools protocol error.
class CdpException implements Exception {
  /// What went wrong.
  final String message;

  /// A DevTools protocol error.
  CdpException(this.message);

  @override
  String toString() => 'CdpException: $message';
}

/// A DevTools protocol event: its method and its params.
typedef CdpEvent = ({String method, Map<String, Object?> params});

/// A DevTools protocol connection to one page.
class CdpSession {
  final WebSocket _socket;
  var _lastId = 0;
  final _pending = <int, Completer<Map<String, Object?>>>{};
  final _events = StreamController<CdpEvent>.broadcast();
  var _closed = false;

  CdpSession._(this._socket) {
    _socket.listen(
      (data) => _onMessage(jsonDecode(data as String) as Map<String, Object?>),
      // A broken connection ends as a closed one (onDone follows).
      onError: (Object _) {},
      onDone: () {
        // A call made from now on fails at once (it would never be answered).
        _closed = true;
        for (var completer in _pending.values) {
          completer.completeError(CdpException('connection closed'));
        }
        _pending.clear();
        _events.close();
      },
    );
  }

  /// Connects to the DevTools web socket [url] of a page.
  static Future<CdpSession> connect(String url) async =>
      CdpSession._(await WebSocket.connect(url));

  /// The events (after their domain is enabled, as `Page.enable`).
  Stream<CdpEvent> get events => _events.stream;

  void _onMessage(Map<String, Object?> message) {
    var id = message['id'];
    if (id is int) {
      var completer = _pending.remove(id);
      var error = message['error'];
      if (error != null) {
        completer?.completeError(CdpException(jsonEncode(error)));
      } else {
        completer?.complete(
          (message['result'] as Map?)?.cast<String, Object?>() ?? {},
        );
      }
    } else if (message['method'] case String method) {
      _events.add((
        method: method,
        params: (message['params'] as Map?)?.cast<String, Object?>() ?? {},
      ));
    }
  }

  /// Calls [method] with [params], returns its result; throws a
  /// [CdpException] once the connection is closed.
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const {},
  ]) {
    if (_closed) {
      return Future.error(CdpException('connection closed ($method)'));
    }
    var id = ++_lastId;
    var completer = _pending[id] = Completer<Map<String, Object?>>();
    _socket.add(jsonEncode({'id': id, 'method': method, 'params': params}));
    return completer.future;
  }

  /// Evaluates the JavaScript [expression] in the page, returns its value
  /// (json), awaited first when [awaitPromise].
  Future<Object?> evaluate(
    String expression, {
    bool awaitPromise = false,
  }) async {
    var result = await call('Runtime.evaluate', {
      'expression': expression,
      'awaitPromise': awaitPromise,
      'returnByValue': true,
    });
    var exception = result['exceptionDetails'];
    if (exception != null) {
      throw CdpException('evaluate: ${jsonEncode(exception)}');
    }
    return (result['result'] as Map?)?['value'];
  }

  /// Closes the connection.
  Future<void> close() => _socket.close();
}

/// Headless Chrome with its DevTools port open, in a temporary profile,
/// run by a process_run [Shell] until [close].
///
/// `DevToolsChrome` does the same and can also show a window (on a virtual
/// display or on the desktop).
class HeadlessChrome {
  final ChromeProcess _chrome;

  /// The DevTools port.
  int get port => _chrome.port;

  HeadlessChrome._(this._chrome);

  /// Starts Chrome ([executable], [findChromeExecutable] by default), with
  /// [arguments] added to the defaults.
  static Future<HeadlessChrome> start({
    String? executable,
    List<String> arguments = const [],
  }) async => HeadlessChrome._(
    await ChromeProcess.start(
      executable: executable ?? findChromeExecutable(),
      arguments: ['--headless=new', '--hide-scrollbars', ...arguments],
      profilePrefix: 'cdp_screenshot_',
    ),
  );

  /// The page Chrome opened, ready for [PageScreenshotter].
  Future<CdpSession> openPage() async {
    var page = (await _chrome.targets()).firstWhere(
      (target) => target['type'] == 'page',
    );
    return CdpSession.connect(page['webSocketDebuggerUrl'] as String);
  }

  /// Stops Chrome and deletes its profile.
  Future<void> close() => _chrome.close();
}

/// Opens [url] in [page] (`Page.enable` called) and waits for its load,
/// [timeout] at most (internal to the screenshotters).
///
/// Always a new load: a [url] differing from the current one by its fragment
/// only, or the same one with a fragment, would be a navigation within the
/// document, without a load event; it is opened from an empty page.
///
/// Throws a [CdpException] when the page cannot be opened (its server not
/// reached): Chrome would show its error page.
Future<void> cdpNavigateAndLoad(
  CdpSession page,
  Uri url, {
  required Duration timeout,
}) async {
  if (!await _navigateAndLoad(page, '$url', timeout)) {
    await _navigateAndLoad(page, 'about:blank', timeout);
    await _navigateAndLoad(page, '$url', timeout);
  }
}

/// False when Chrome stayed in the document it shows.
Future<bool> _navigateAndLoad(
  CdpSession page,
  String url,
  Duration timeout,
) async {
  var loaded = Completer<void>();
  // Not awaited when the navigation fails.
  loaded.future.ignore();
  var subscription = page.events.listen(
    (event) {
      if (event.method == 'Page.loadEventFired' && !loaded.isCompleted) {
        loaded.complete();
      }
    },
    onDone: () {
      if (!loaded.isCompleted) {
        loaded.completeError(CdpException('connection closed ($url)'));
      }
    },
  );
  try {
    var result = await page.call('Page.navigate', {'url': url});
    if (result['errorText'] case String error when error.isNotEmpty) {
      throw CdpException('$url: $error');
    }
    // Omitted by a navigation within the document.
    if (result['loaderId'] == null) {
      return false;
    }
    await loaded.future.timeout(timeout);
    return true;
  } finally {
    await subscription.cancel();
  }
}

/// Captures pages in one Chrome tab.
class PageScreenshotter {
  /// The tab.
  final CdpSession page;

  PageScreenshotter._(this.page);

  /// Enables the page events [capture] waits for.
  static Future<PageScreenshotter> open(CdpSession page) async {
    await page.call('Page.enable');
    return PageScreenshotter._(page);
  }

  /// A png of [url] in [view]: the whole page when [fullPage], the window
  /// otherwise, or its top [clipHeight] css pixels when given.
  ///
  /// Throws a [CdpException] when [url] cannot be opened (its server not
  /// reached).
  ///
  /// After the load and the fonts, [script] runs in the page (awaited when
  /// it returns a promise) and its images are decoded, then the capture
  /// waits [settle] (animations, client code).
  ///
  /// [transparent] keeps the pixels the page does not paint transparent (an
  /// icon) instead of the white default background. Chrome keeps it for the
  /// next captures, of its other pages too: capture the opaque images with
  /// another [HeadlessChrome]. Without it, the background stays as it is
  /// (an `Emulation.setDefaultBackgroundColorOverride` of the caller
  /// included).
  Future<Uint8List> capture(
    Uri url,
    ScreenshotView view, {
    String? script,
    bool fullPage = true,
    int? clipHeight,
    Duration settle = const Duration(milliseconds: 1600),
    bool transparent = false,
  }) async {
    await _setSize(view, view.height);
    if (transparent) {
      await page.call('Emulation.setDefaultBackgroundColorOverride', {
        'color': {'r': 0, 'g': 0, 'b': 0, 'a': 0},
      });
    }
    await page.call('Emulation.setEmulatedMedia', {
      'features': [
        {'name': 'prefers-color-scheme', 'value': view.dark ? 'dark' : 'light'},
      ],
    });
    await cdpNavigateAndLoad(page, url, timeout: const Duration(seconds: 60));
    await page.evaluate(
      'document.fonts.ready.then(() => true)',
      awaitPromise: true,
    );
    if (script != null) {
      await page.evaluate(script, awaitPromise: true);
      // A lazy image below the fold never loads in a window sized view:
      // its decode would never end. Loaded at once, a full page capture
      // shows it; the wait is bounded all the same.
      await page
          .evaluate(
            "document.querySelectorAll('img[loading=lazy]')"
            ".forEach((i) => i.loading = 'eager');"
            'Promise.all([...document.images].map((i) => i.decode().catch(() => 0)))',
            awaitPromise: true,
          )
          .timeout(const Duration(seconds: 30), onTimeout: () => null);
    }
    await Future<void>.delayed(settle);
    if (fullPage && clipHeight == null) {
      var height =
          await page.evaluate(
                'Math.ceil(document.documentElement.scrollHeight)',
              )
              as num;
      await _setSize(view, max(view.height, height.toInt()));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    var shot = await page.call('Page.captureScreenshot', {
      'format': 'png',
      if (clipHeight != null)
        'clip': {
          'x': 0,
          'y': 0,
          'width': view.width,
          'height': clipHeight,
          'scale': 1,
        },
    });
    return base64Decode(shot['data'] as String);
  }

  Future<void> _setSize(ScreenshotView view, int height) =>
      page.call('Emulation.setDeviceMetricsOverride', {
        'width': view.width,
        'height': height,
        'deviceScaleFactor': view.scale,
        'mobile': view.mobile,
      });
}

/// The width and height of a png, from its header.
(int width, int height) pngSize(Uint8List png) {
  var data = ByteData.sublistView(png);
  return (data.getUint32(16), data.getUint32(20));
}
