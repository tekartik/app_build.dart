// ignore_for_file: avoid_print

/// A page with a text input and a submit button, served with its api by a
/// local server: Chrome ([DevToolsChrome], headless, in a window on a virtual
/// display, or in a window on the desktop) types a text and presses the
/// button, the server catches the api call.
///
/// ```bash
/// dart run example/devtools_chrome_form.dart [headless|virtual|visible] [text]
/// ```
///
/// One script per display in `tool/`: `devtools_chrome_form_headless.dart`,
/// `devtools_chrome_form_virtual.dart`, `devtools_chrome_form_visible.dart`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';
import 'package:tekartik_common_build/headless_chrome.dart';

/// The form page: the text of `#text` is posted to `/api/submit` when
/// `#submit` is pressed, and the answer shown in `#status`.
const formPageHtml = '''
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>DevTools Chrome form</title>
<style>
  body { font: 20px sans-serif; margin: 40px; }
  input, button { font: inherit; padding: 6px 12px; }
</style>
</head>
<body>
<h1>DevTools Chrome form</h1>
<input id="text" placeholder="Some text">
<button id="submit">Submit</button>
<p id="status"></p>
<script>
document.getElementById('submit').addEventListener('click', async () => {
  const text = document.getElementById('text').value;
  const response = await fetch('/api/submit', {
    method: 'POST',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify({text}),
  });
  const result = await response.json();
  document.getElementById('status').textContent = 'Sent: ' + result.text;
});
</script>
</body>
</html>
''';

/// A local server of [formPageHtml] and its api: every text posted to
/// `/api/submit` is added to [submitted].
class FormServer {
  FormServer._(this._server) {
    _server.listen(_serve);
  }

  final HttpServer _server;
  final _submitted = StreamController<String>.broadcast();

  /// The texts posted to `/api/submit`, as they arrive.
  Stream<String> get submitted => _submitted.stream;

  /// The page url.
  Uri get uri => Uri.parse('http://127.0.0.1:${_server.port}/');

  /// Starts the server on a free local port.
  static Future<FormServer> start() async =>
      FormServer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  Future<void> _serve(HttpRequest request) async {
    var response = request.response;
    if (request.method == 'POST' && request.uri.path == '/api/submit') {
      var body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      var text = body['text'] as String;
      print('server: /api/submit received ${jsonEncode(text)}');
      _submitted.add(text);
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'text': text}));
    } else if (request.uri.path == '/') {
      response.headers.contentType = ContentType.html;
      response.write(formPageHtml);
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }

  /// Stops the server.
  Future<void> close() async {
    await _server.close(force: true);
    await _submitted.close();
  }
}

/// Opens the form in a Chrome shown as [display], types [text] in it and
/// presses Submit (real input events), returns the text the server received
/// once the page shows its answer.
///
/// [stepDelay] slows the steps (and the typing) to watch them in a window;
/// [beforeClose] runs before Chrome is closed (a screenshot, a pause).
Future<String> runDevToolsChromeForm({
  ChromeDisplay display = ChromeDisplay.headless,
  String text = 'Hello DevTools',
  Duration stepDelay = Duration.zero,
  Future<void> Function(DevToolsChrome chrome)? beforeClose,
}) async {
  var server = await FormServer.start();
  try {
    var chrome = await DevToolsChrome.start(
      display: display,
      width: 900,
      height: 600,
    );
    try {
      var page = await chrome.openPage();
      try {
        // A window is not always the active one (a virtual display has no
        // window manager): the page gets the input as if it had the focus.
        await page.call('Emulation.setFocusEmulationEnabled', {
          'enabled': true,
        });
        await page.call('Page.navigate', {'url': '${server.uri}'});
        await _waitFor(page, "!!document.getElementById('submit')");
        await Future<void>.delayed(stepDelay);

        await _clickUntilFocused(page, '#text');
        if (stepDelay > Duration.zero) {
          for (var char in text.split('')) {
            await page.call('Input.insertText', {'text': char});
            await Future<void>.delayed(const Duration(milliseconds: 80));
          }
        } else {
          await page.call('Input.insertText', {'text': text});
        }
        // Typed in the field (or a clear failure, rather than an empty
        // text posted).
        await _waitFor(
          page,
          "document.getElementById('text').value === ${jsonEncode(text)}",
        );
        await Future<void>.delayed(stepDelay);

        // Listening before the click.
        var received = server.submitted.first;
        var value = await _clickUntil(page, '#submit', received);
        await _waitFor(
          page,
          "document.getElementById('status').textContent === "
          '${jsonEncode('Sent: $text')}',
        );
        await Future<void>.delayed(stepDelay);
        await beforeClose?.call(chrome);
        return value;
      } finally {
        await page.close();
      }
    } finally {
      await chrome.close();
    }
  } finally {
    await server.close();
  }
}

/// Runs the form with [display] and reports it: on a virtual display, a
/// screenshot of its screen (with ImageMagick `import`); on the desktop, the
/// window stays open until Enter is pressed.
Future<void> devToolsChromeFormMain(
  ChromeDisplay display, {
  String text = 'Hello DevTools',
}) async {
  print('Chrome: ${display.name}');
  var received = await runDevToolsChromeForm(
    display: display,
    text: text,
    stepDelay: display == ChromeDisplay.visible
        ? const Duration(milliseconds: 600)
        : Duration.zero,
    beforeClose: (chrome) async {
      var virtualDisplay = chrome.virtualDisplay;
      if (virtualDisplay != null && whichSync('import') != null) {
        var file = join(
          '.dart_tool',
          'tekartik_common_build',
          'devtools_chrome_form_virtual.png',
        );
        await Directory(dirname(file)).create(recursive: true);
        await Shell(verbose: false).runExecutableArguments('import', [
          '-display',
          virtualDisplay.display,
          '-window',
          'root',
          file,
        ]);
        print('screen of ${virtualDisplay.display}: ${absolute(file)}');
      }
      if (display == ChromeDisplay.visible) {
        print('Press Enter to close Chrome');
        stdin.readLineSync();
      }
    },
  );
  print('received: ${jsonEncode(received)}');
}

Future<void> main(List<String> arguments) async {
  var display = arguments.isEmpty
      ? ChromeDisplay.headless
      : ChromeDisplay.values.byName(arguments.first);
  await devToolsChromeFormMain(
    display,
    text: arguments.length > 1 ? arguments[1] : 'Hello DevTools',
  );
}

/// Waits until [expression] is true in [page].
Future<void> _waitFor(CdpSession page, String expression) async {
  var sw = Stopwatch()..start();
  while (sw.elapsed < const Duration(seconds: 30)) {
    try {
      if (await page.evaluate(expression) == true) {
        return;
      }
    } on CdpException {
      // Navigating.
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  throw TimeoutException('$expression still false');
}

/// Clicks the middle of the element matching [selector], as a user would.
Future<void> _click(CdpSession page, String selector) async {
  var center =
      await page.evaluate('''
(() => {
  const rect = document.querySelector(${jsonEncode(selector)}).getBoundingClientRect();
  return [rect.x + rect.width / 2, rect.y + rect.height / 2];
})()''')
          as List;
  await page.call('Input.dispatchMouseEvent', {
    'type': 'mouseMoved',
    'x': center[0],
    'y': center[1],
  });
  for (var type in ['mousePressed', 'mouseReleased']) {
    await page.call('Input.dispatchMouseEvent', {
      'type': type,
      'x': center[0],
      'y': center[1],
      'button': 'left',
      'clickCount': 1,
    });
  }
}

/// Clicks the element matching [selector] until [done] completes. One click
/// is enough on a desktop; on a GitHub runner, the click of the window on
/// the virtual display once had no effect (cause not found): a click sent
/// again is printed with the state of the page.
Future<T> _clickUntil<T>(
  CdpSession page,
  String selector,
  Future<T> done,
) async {
  for (var attempt = 1; attempt <= 8; attempt++) {
    if (attempt > 1) {
      print('click $selector again ($attempt): ${await _pageState(page)}');
    }
    await _click(page, selector);
    try {
      return await done.timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // Clicking again.
    }
  }
  throw TimeoutException(
    'click on $selector without effect: ${await _pageState(page)}',
  );
}

/// Clicks the element matching [selector] until it has the focus, as
/// [_clickUntil]: on a GitHub runner, the click of the text field on the
/// virtual display once had no effect, the text typed then went nowhere and
/// the form posted an empty text (2026-12-04).
Future<void> _clickUntilFocused(CdpSession page, String selector) async {
  var focused =
      'document.activeElement === '
      'document.querySelector(${jsonEncode(selector)})';
  for (var attempt = 1; attempt <= 8; attempt++) {
    if (attempt > 1) {
      print('click $selector again ($attempt): ${await _pageState(page)}');
    }
    await _click(page, selector);
    var stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < const Duration(seconds: 3)) {
      if (await page.evaluate(focused) == true) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
  throw TimeoutException(
    'click on $selector without focus: ${await _pageState(page)}',
  );
}

/// What tells why an input had no effect (json).
Future<Object?> _pageState(CdpSession page) => page.evaluate('''
JSON.stringify({
  focus: document.hasFocus(),
  visibility: document.visibilityState,
  active: document.activeElement && document.activeElement.id,
  text: document.getElementById('text').value,
  status: document.getElementById('status').textContent,
  paints: performance.getEntriesByType('paint').length,
  size: [innerWidth, innerHeight],
})''');
