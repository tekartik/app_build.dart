import 'package:tekartik_common_build/headless_chrome.dart';

import '../example/devtools_chrome_form.dart';

/// The form example with Chrome in a normal window on the desktop, slowed down to watch it; Enter closes it.
Future<void> main() => devToolsChromeFormMain(ChromeDisplay.visible);
