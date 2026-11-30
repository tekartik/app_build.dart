@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:tekartik_common_build/headless_chrome.dart';
import 'package:tekartik_flutter_driver_build/flutter_driver_build.dart';
import 'package:test/test.dart';

/// A page answering as the flutter_driver extension of a web app does:
/// `window.$flutterDriver(json)` leaves its answer, later, in
/// `window.$flutterDriverResult`.
const _page = r'''
<!doctype html>
<html><head><meta charset="utf-8"><title>driver</title></head><body>
<script>
window.commands = [];
window.$flutterDriverResult = null;
window.$flutterDriver = function (message) {
  var params = JSON.parse(message);
  window.commands.push(params);
  setTimeout(function () {
    var result;
    if (params.command === 'request_data' && params.message === 'fail') {
      result = {isError: true, response: 'boom'};
    } else if (params.command === 'request_data') {
      result = {isError: false, response: {message: 'echo ' + params.message}};
    } else {
      result = {isError: false, response: {}};
    }
    window.$flutterDriverResult = JSON.stringify(result);
  }, 20);
};
</script>
</body></html>
''';

void main() {
  String? noChrome;
  try {
    findChromeExecutable();
  } catch (_) {
    noChrome = 'Chrome not found';
  }

  test(
    'commands through the DevTools protocol',
    () async {
      var server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        request.response.headers.contentType = ContentType.html;
        request.response.write(_page);
        await request.response.close();
      });
      var chrome = await DevToolsChrome.start();
      try {
        var page = await chrome.openPage();
        await page.call('Page.navigate', {
          'url': 'http://127.0.0.1:${server.port}/',
        });
        var driver = await CdpFlutterDriver.connect(page);

        // A quote and a backslash survive the JavaScript string.
        expect(
          await driver.requestData("it's a \\ test"),
          "echo it's a \\ test",
        );
        await driver.tap(find.byValueKey('add_list'));
        // Sent at once, answered in order (a single answer slot).
        var answers = await Future.wait([
          driver.requestData('1'),
          driver.requestData('2'),
          driver.requestData('3'),
        ]);
        expect(answers, ['echo 1', 'echo 2', 'echo 3']);
        await expectLater(
          driver.requestData('fail'),
          throwsA(
            isA<DriverError>().having((e) => '$e', 'text', contains('boom')),
          ),
        );
        // Usable after an error.
        expect(await driver.requestData('again'), 'echo again');

        var tap = (await page.evaluate('window.commands[1]') as Map)
            .cast<String, Object?>();
        expect(tap['command'], 'tap');
        expect(tap['finderType'], 'ByValueKey');
        expect(tap['keyValueString'], 'add_list');

        var png = await driver.screenshot();
        expect(png.sublist(1, 4), 'PNG'.codeUnits);
        await page.close();
      } finally {
        await chrome.close();
        await server.close(force: true);
      }
    },
    skip: noChrome ?? false,
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
