@TestOn('vm')
library;

import 'package:tekartik_common_build/headless_chrome.dart';
import 'package:test/test.dart';

import '../example/devtools_chrome_form.dart';

void main() {
  String? noChrome;
  try {
    findChromeExecutable();
  } catch (_) {
    noChrome = 'Chrome not found';
  }
  // A window on the desktop (ChromeDisplay.visible) is for manual runs:
  // tool/devtools_chrome_form_visible.dart.
  test(
    'headless: the form posts its text',
    () async {
      expect(await runDevToolsChromeForm(text: 'headless'), 'headless');
    },
    skip: noChrome ?? false,
    timeout: const Timeout(Duration(minutes: 1)),
  );
  test(
    'virtual display: the form posts its text',
    () async {
      expect(
        await runDevToolsChromeForm(
          display: ChromeDisplay.virtual,
          text: 'virtual',
          beforeClose: (chrome) async {
            expect(chrome.virtualDisplay!.display, startsWith(':'));
          },
        ),
        'virtual',
      );
    },
    skip:
        noChrome ??
        (VirtualDisplay.isSupported ? false : 'Xvfb not found (Linux only)'),
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
