import 'package:tekartik_common_build/headless_chrome.dart';

import '../example/devtools_chrome_form.dart';

/// The form example with Chrome headless (no window).
Future<void> main() => devToolsChromeFormMain(ChromeDisplay.headless);
