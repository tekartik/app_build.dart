import 'dart:async';
import 'dart:convert';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:tekartik_common_build/headless_chrome.dart';

/// A flutter_driver of a Flutter web app in a Chrome tab, through the
/// DevTools protocol: no VM service, so any tab running an app with the
/// driver extension can be driven (two tabs of one Chrome, a release build).
///
/// On the web, the driver extension registers `window.$flutterDriver`: it
/// takes a command as JSON and leaves its answer in
/// `window.$flutterDriverResult` (what `flutter drive` uses through
/// WebDriver). The finders and commands of [FlutterDriver] work as usual
/// (`tap`, `waitFor`, `enterText`, `requestData`...).
class CdpFlutterDriver extends FlutterDriver {
  CdpFlutterDriver._(this.page);

  /// The DevTools connection to the tab.
  final CdpSession page;

  // One command at a time: the answer has a single slot.
  Future<void> _last = Future<void>.value();

  /// The driver of the app in [page], once its driver extension is there
  /// (the app is loaded): [timeout] at most.
  static Future<CdpFlutterDriver> connect(
    CdpSession page, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    var stopwatch = Stopwatch()..start();
    while (true) {
      try {
        if (await page.evaluate(r'typeof window.$flutterDriver') ==
            'function') {
          return CdpFlutterDriver._(page);
        }
      } on CdpException {
        // Navigating.
      }
      if (stopwatch.elapsed > timeout) {
        throw TimeoutException('No flutter driver extension in the page');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  @override
  Future<Map<String, dynamic>> sendCommand(Command command) {
    var result = _last.then((_) => _send(command));
    _last = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Map<String, dynamic>> _send(Command command) async {
    var message = jsonEncode(command.serialize());
    await page.evaluate(
      'window.\$flutterDriverResult = null; '
      'window.\$flutterDriver(${jsonEncode(message)}); 0',
    );
    // The extension applies the timeout of the command, a margin above it.
    var timeout =
        (command.timeout ?? const Duration(seconds: 30)) +
        const Duration(seconds: 5);
    var stopwatch = Stopwatch()..start();
    Object? data;
    while (true) {
      data = await page.evaluate(r'window.$flutterDriverResult ?? null');
      if (data != null) {
        break;
      }
      if (stopwatch.elapsed > timeout) {
        throw DriverError(
          'No answer to ${command.kind} after ${timeout.inSeconds} s',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await page.evaluate(r'window.$flutterDriverResult = null; 0');
    var response = (jsonDecode(data as String) as Map).cast<String, dynamic>();
    if (response['isError'] == true) {
      throw DriverError(
        'Error in Flutter application: ${response['response']}',
      );
    }
    return (response['response'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{};
  }

  /// A png of the tab.
  @override
  Future<List<int>> screenshot({
    ScreenshotFormat format = ScreenshotFormat.png,
  }) async {
    var result = await page.call('Page.captureScreenshot', {'format': 'png'});
    return base64Decode(result['data'] as String);
  }

  /// Nothing to close: the tab belongs to who opened it.
  @override
  Future<void> close() async {}
}
