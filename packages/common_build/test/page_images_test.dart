@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart';
import 'package:tekartik_common_build/headless_chrome.dart';
import 'package:test/test.dart';

/// The color type of a png (6: truecolor with alpha), from its header.
int pngColorType(Uint8List png) => png[25];

/// The color of the top left pixel of an 8 bit truecolor [png] (its first
/// row's filters leave it as is), its alpha 255 without an alpha channel.
(int, int, int, int) pngFirstPixel(Uint8List png) {
  var data = ByteData.sublistView(png);
  var idat = BytesBuilder();
  for (var offset = 8; offset < png.length;) {
    var length = data.getUint32(offset);
    var type = ascii.decode(png.sublist(offset + 4, offset + 8));
    if (type == 'IDAT') {
      idat.add(png.sublist(offset + 8, offset + 8 + length));
    }
    offset += 12 + length;
  }
  var pixels = ZLibDecoder().convert(idat.takeBytes());
  // pixels[0] is the filter of the first row.
  var alpha = pngColorType(png) == 6 ? pixels[4] : 255;
  return (pixels[1], pixels[2], pixels[3], alpha);
}

void main() {
  String? noChrome;
  try {
    findChromeExecutable();
  } catch (_) {
    noChrome = 'Chrome not found';
  }
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('page_images_test_');
    File(join(dir.path, 'file.html')).writeAsStringSync(
      '<html><body style="margin:0;background:#00f">file</body></html>',
    );
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test(
    'withPageImages',
    () async {
      var icon =
          '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">'
          '<circle cx="5" cy="5" r="4" fill="red"/></svg>';
      await withPageImages(
        root: dir.path,
        pages: (path) => path == '/icon.svg' ? utf8.encode(icon) : null,
        action: (capture) async {
          // A page made in code, written to a file.
          var file = join(dir.path, 'out', 'icon.png');
          var png = await capture(
            '/icon.svg',
            width: 24,
            height: 12,
            file: file,
          );
          expect(pngSize(png), (24, 12));
          expect(File(file).readAsBytesSync(), png);
          expect(pngColorType(png), 6);
          // A file of the folder.
          expect(pngSize(await capture('/file.html', width: 8, height: 4)), (
            8,
            4,
          ));
          // The favicon: 3 sizes.
          var icoFile = join(dir.path, 'out', 'favicon.ico');
          var ico = await captureFaviconIco(
            capture,
            '/icon.svg',
            icoFile: icoFile,
          );
          expect(ByteData.sublistView(ico).getUint16(4, Endian.little), 3);
          expect([ico[6], ico[22], ico[38]], [16, 32, 48]);
          expect(File(icoFile).readAsBytesSync(), ico);
        },
      );
    },
    skip: noChrome ?? false,
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test(
    'PageScreenshotter.capture transparent',
    () async {
      var url = Uri.file(join(dir.path, 'empty.html'));
      File(
        url.toFilePath(),
      ).writeAsStringSync('<html><body style="margin:0"></body></html>');
      // Chrome keeps a transparent background: each case in its own.
      Future<void> withScreenshotter(
        Future<void> Function(
          Future<(int, int, int, int)> Function({bool transparent}) pixel,
          PageScreenshotter screenshotter,
        )
        action,
      ) async {
        var chrome = await HeadlessChrome.start();
        try {
          var screenshotter = await PageScreenshotter.open(
            await chrome.openPage(),
          );
          await action(
            ({bool transparent = false}) async => pngFirstPixel(
              await screenshotter.capture(
                url,
                const ScreenshotView('pixel', width: 4, height: 4),
                fullPage: false,
                settle: Duration.zero,
                transparent: transparent,
              ),
            ),
            screenshotter,
          );
        } finally {
          await chrome.close();
        }
      }

      await withScreenshotter((pixel, screenshotter) async {
        expect(await pixel(), (255, 255, 255, 255));
        // An override of the caller stays.
        await screenshotter.page.call(
          'Emulation.setDefaultBackgroundColorOverride',
          {
            'color': {'r': 0, 'g': 0, 'b': 0, 'a': 0},
          },
        );
        expect((await pixel()).$4, 0);
      });
      await withScreenshotter((pixel, _) async {
        expect((await pixel(transparent: true)).$4, 0);
      });
    },
    skip: noChrome ?? false,
    timeout: const Timeout(Duration(minutes: 1)),
  );
}
