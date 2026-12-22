@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_common_build/site_screenshots.dart';
import 'package:test/test.dart';

void main() {
  String? noChrome;
  try {
    findChromeExecutable();
  } catch (_) {
    noChrome = 'Chrome not found';
  }
  late Directory dir;
  late String root;
  late String out;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('page_navigation_test_');
    root = join(dir.path, 'site');
    out = join(dir.path, 'out');
    await Directory(root).create();
    // A page with the element a Flutter web app draws in.
    await File(join(root, 'index.html')).writeAsString(
      '<html><body><p id="b">b</p><flutter-view></flutter-view></body></html>',
    );
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  List<String> names(List<File> files) => [
    for (var file in files) basename(file.path),
  ];

  group('a url with a fragment', skip: noChrome ?? false, () {
    // The same one in the second view, then another fragment of the page:
    // within the document already open, no load event.
    const pages = [
      SiteScreenshotPage('one', '/#b'),
      SiteScreenshotPage('two', '/#c'),
    ];
    const expected = [
      'one_desktop.png',
      'two_desktop.png',
      'one_mobile.png',
      'two_mobile.png',
    ];

    test('captureSiteScreenshots', () async {
      expect(
        names(await captureSiteScreenshots(root: root, pages: pages, out: out)),
        expected,
      );
      // Again and again the same url.
      expect(
        names(
          await captureSiteScreenshots(
            root: root,
            pages: [pages.first],
            out: out,
          ),
        ),
        ['one_desktop.png', 'one_mobile.png'],
      );
    });

    test('captureFlutterWebScreenshots', () async {
      expect(
        names(
          await captureFlutterWebScreenshots(
            root: root,
            pages: pages,
            out: out,
            views: const [screenshotDesktop, screenshotMobile],
            settle: const Duration(milliseconds: 100),
          ),
        ),
        expected,
      );
    });

    test('the page is loaded again', () async {
      await withScreenshotSite(
        root: root,
        action: (url) async {
          var chrome = await HeadlessChrome.start();
          try {
            var page = await chrome.openPage();
            var screenshotter = await PageScreenshotter.open(page);
            var pageUrl = screenshotPageUrl(url, '/#b');
            await screenshotter.capture(
              pageUrl,
              screenshotDesktop,
              script: 'window.before = true',
              settle: Duration.zero,
            );
            expect(await page.evaluate('window.before === true'), isTrue);
            await screenshotter.capture(
              pageUrl,
              screenshotMobile,
              settle: Duration.zero,
            );
            expect(await page.evaluate('window.before === true'), isFalse);
            expect(await page.evaluate('location.hash'), '#b');
          } finally {
            await chrome.close();
          }
        },
      );
    });
  }, timeout: const Timeout(Duration(seconds: 50)));

  test(
    'a site that does not answer is an error, not a picture of it',
    () async {
      // A port nothing listens on any more.
      var server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      var url = Uri.parse('http://127.0.0.1:${server.port}');
      await server.close();
      const pages = [SiteScreenshotPage('down', '/')];
      var isNavigationError = throwsA(
        isA<CdpException>().having(
          (e) => e.message,
          'message',
          contains('ERR_CONNECTION_REFUSED'),
        ),
      );
      await expectLater(
        captureSiteScreenshots(url: url, pages: pages, out: out),
        isNavigationError,
      );
      await expectLater(
        captureFlutterWebScreenshots(url: url, pages: pages, out: out),
        isNavigationError,
      );
      expect(Directory(out).listSync(), isEmpty);
    },
    skip: noChrome ?? false,
    timeout: const Timeout(Duration(seconds: 50)),
  );
}
