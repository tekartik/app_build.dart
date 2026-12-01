@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:tekartik_flutter_build/desktop_publish.dart';
import 'package:test/test.dart';

void main() {
  test('the key of a file', () {
    expect(
      [
        'my_app-1.2.3+4-windows-x64-setup.exe',
        'My_App_Setup.EXE',
        'my_app-1.2.3+4-windows-x64.zip',
        'my_app-1.2.3+4-linux-x64.tar.gz',
        'my_app-1.2.3+4.tar.xz',
        'my_app_1.2.3+4_amd64.deb',
        'my_app-1.2.3+4-macos.dmg',
        'My_App.AppImage',
        // A Windows path, its drive not in the way.
        r'C:\out\my_app-1.2.3+4-windows-x64.zip',
        'out/my_app.msi',
      ].map(flutterDesktopPublishKeyOf),
      [
        'setup.exe',
        'setup.exe',
        'zip',
        'tar.gz',
        'tar.xz',
        'deb',
        'dmg',
        'appimage',
        'zip',
        'msi',
      ],
    );
    // Not a package.
    for (var name in [
      'my_app-setup.iss',
      'my_app.exe',
      'latest.json',
      'my_app',
      '.tar.gz',
      '',
    ]) {
      expect(flutterDesktopPublishKeyOf(name), isNull, reason: name);
    }
  });

  test('the files of a folder, and their table', () async {
    var dir = await Directory.systemTemp.createTemp('desktop_publish_test');
    addTearDown(() => dir.delete(recursive: true));
    await File(join(dir.path, 'b-1.0.0-windows-x64.zip')).writeAsString('zip');
    await File(
      join(dir.path, 'a-1.0.0-windows-x64-setup.exe'),
    ).writeAsString('exe');
    // The script of the installer, the folder of the app: not published.
    await File(
      join(dir.path, 'a-1.0.0-windows-x64-setup.iss'),
    ).writeAsString('iss');
    await Directory(join(dir.path, 'a-1.0.0-windows-x64')).create();
    var files = await flutterDesktopPublishFiles(dir.path);
    expect(files.map((file) => file.name), [
      'a-1.0.0-windows-x64-setup.exe',
      'b-1.0.0-windows-x64.zip',
    ]);
    expect(files.first.key, 'setup.exe');
    expect(files.first.size, 3);
    // The SHA-256 of `exe`.
    expect(files.first.sha256, sha256.convert(utf8.encode('exe')).toString());
    expect(files.first.toJson(), {
      'key': 'setup.exe',
      'name': 'a-1.0.0-windows-x64-setup.exe',
      'size': 3,
      'sha256': files.first.sha256,
    });
    var markdown = flutterDesktopPublishMarkdown(files);
    expect(markdown, startsWith('### Files to publish\n'));
    expect(markdown, contains('| `b-1.0.0-windows-x64.zip` | `zip` | 3 | `'));
    expect(flutterDesktopPublishMarkdown([]), contains('None.'));
  });
}
