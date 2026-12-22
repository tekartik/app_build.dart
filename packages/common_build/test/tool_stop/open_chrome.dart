import 'dart:io';

import 'package:tekartik_common_build/headless_chrome.dart';

/// Opens a headless Chrome, says so, and waits to be stopped
/// (`../tool_stop_test.dart`); `signals` to close it then.
Future<void> main(List<String> arguments) async {
  if (arguments.contains('signals')) {
    closeChromeOnSignal();
  }
  var chrome = await HeadlessChrome.start();
  stdout.writeln('port ${chrome.port}');
  await Future<void>.delayed(const Duration(minutes: 2));
  await chrome.close();
}
