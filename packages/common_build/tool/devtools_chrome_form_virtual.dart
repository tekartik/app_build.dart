import 'package:tekartik_common_build/headless_chrome.dart';

import '../example/devtools_chrome_form.dart';

/// The form example with Chrome in a normal window on a virtual display (Xvfb, Linux), never on the desktop; prints a screenshot of that display.
Future<void> main() => devToolsChromeFormMain(ChromeDisplay.virtual);
