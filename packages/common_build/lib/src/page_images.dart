import 'dart:convert';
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

/// The png icons [writeSvgWebIcons] writes: the page of the logo drawn
/// (`tile`, `square` or `maskable`), the file under the web folder (url
/// style), its size in pixels.
const _svgWebIcons = <(String, String, int)>[
  ('tile', 'icons/Icon-192.png', 192),
  ('tile', 'icons/Icon-512.png', 512),
  ('maskable', 'icons/Icon-maskable-192.png', 192),
  ('maskable', 'icons/Icon-maskable-512.png', 512),
  ('square', 'icons/apple-touch-icon.png', 180),
  ('tile', 'favicon.png', 64),
];

/// Writes the png icons of the web app of [webDir] drawn from its svg logo
/// [svg] (a file of [webDir]) in headless Chrome ([executable], else
/// [findChromeExecutable]): the svg stays the source, an install icon, a
/// home screen icon and the favicon of an older browser want pngs.
///
/// The logo is drawn on a 512 grid: a `rect` of class `tile` (its
/// background, its corners rounded by `rx`), the rest in groups of class
/// `mark`. Written in [webDir]:
/// - `icons/Icon-192.png`, `icons/Icon-512.png`: the logo as drawn, its
///   corners transparent (the icons of `manifest.json`);
/// - `icons/Icon-maskable-192.png`, `icons/Icon-maskable-512.png`: the tile
///   square to the edges, the marks at 80 % around the center (the safe
///   zone of a maskable icon: the system cuts its own shape);
/// - `icons/apple-touch-icon.png` (180): the tile square, opaque (iOS
///   rounds it, a transparent corner would turn black);
/// - `favicon.png` (64): the logo as drawn.
///
/// Returns the files written.
Future<List<String>> writeSvgWebIcons({
  required String webDir,
  String svg = 'logo.svg',
  String? executable,
}) async {
  var source = (await File(
    join(webDir, svg),
  ).readAsString()).replaceFirst(RegExp(r'^\s*<\?xml[^>]*\?>'), '');
  String page({bool square = false, bool safe = false}) =>
      '''
<!DOCTYPE html><html><head><style>
html, body { margin: 0; background: transparent; }
svg { display: block; width: 100vw; height: 100vh; }
${square ? 'svg rect.tile { rx: 0; }' : ''}
${safe ? 'svg .mark { transform: scale(0.8); transform-origin: 256px 256px; }' : ''}
</style></head><body>$source</body></html>''';
  var pages = {
    '/_svg_web_icons/tile.html': page(),
    '/_svg_web_icons/square.html': page(square: true),
    '/_svg_web_icons/maskable.html': page(square: true, safe: true),
  };
  return withPageImages(
    root: webDir,
    executable: executable,
    pages: (path) {
      var html = pages[path];
      return html == null ? null : utf8.encode(html);
    },
    action: (capture) async {
      var files = <String>[];
      for (var (kind, file, size) in _svgWebIcons) {
        var path = joinAll([webDir, ...url.split(file)]);
        await capture(
          '/_svg_web_icons/$kind.html',
          width: size,
          height: size,
          file: path,
        );
        files.add(path);
      }
      return files;
    },
  );
}
