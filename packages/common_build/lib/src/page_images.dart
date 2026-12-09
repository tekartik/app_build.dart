import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart';

import 'headless_chrome.dart';
import 'ico.dart';
import 'static_site_server.dart';

/// Captures a page of the local server of [withPageImages]: the url [path]
/// in a [width] x [height] window (css pixels, at scale 1), written to the
/// png [file] when given; returns the png.
typedef PageImageCapture =
    Future<Uint8List> Function(
      String path, {
      required int width,
      required int height,
      String? file,
    });

/// Runs [action] with a [PageImageCapture] of a local server
/// ([StaticSiteServer]): the files of [root], and the [pages] made in code
/// first (a share image page rendered from a component, an svg icon).
///
/// Chrome is headless ([executable], else [findChromeExecutable]); each
/// capture waits for the load and the fonts, then [settle], and keeps
/// transparent what the page does not paint (an icon on no background).
Future<T> withPageImages<T>({
  required String root,
  StaticSitePages? pages,
  String? executable,
  Duration settle = const Duration(milliseconds: 300),
  required Future<T> Function(PageImageCapture capture) action,
}) async {
  var server = await StaticSiteServer.start(root, pages: pages);
  try {
    var chrome = await HeadlessChrome.start(executable: executable);
    try {
      var page = await chrome.openPage();
      try {
        var screenshotter = await PageScreenshotter.open(page);
        return await action((
          path, {
          required width,
          required height,
          file,
        }) async {
          var png = await screenshotter.capture(
            Uri.parse('${server.uri}$path'),
            ScreenshotView('image', width: width, height: height),
            fullPage: false,
            settle: settle,
            transparent: true,
          );
          if (file != null) {
            await Directory(dirname(file)).create(recursive: true);
            await File(file).writeAsBytes(png);
          }
          return png;
        });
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

/// Writes the favicon [icoFile] from the page [path] (an svg icon) captured
/// at each of [sizes] in pixels ([icoFromPngs]); returns it.
Future<Uint8List> captureFaviconIco(
  PageImageCapture capture,
  String path, {
  required String icoFile,
  List<int> sizes = const [16, 32, 48],
}) async {
  var ico = icoFromPngs({
    for (var size in sizes)
      size: await capture(path, width: size, height: size),
  });
  await Directory(dirname(icoFile)).create(recursive: true);
  await File(icoFile).writeAsBytes(ico);
  return ico;
}
