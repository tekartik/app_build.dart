@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';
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

  test('the version of a file', () {
    for (var name in [
      'my_app-1.2.3+4-windows-x64-setup.exe',
      'my_app-1.2.3+4-macos.dmg',
      'my_app_1.2.3+4_amd64.deb',
      'my_app-1.2.3+4.tar.xz',
      'my_app-1.2.3-linux-x64.tar.gz',
      'my_app-1.2.3.msi',
      'my_app-1.2.3.4-setup.exe',
      'my_app-v1.2.3+4.zip',
      // No version in its name.
      'My_App_Setup.EXE',
      r'C:\out-1.2.2\my_app.msi',
    ]) {
      expect(
        flutterDesktopPublishIsOfVersion(name, '1.2.3+4'),
        isTrue,
        reason: name,
      );
    }
    for (var name in [
      'my_app-1.2.2+3-windows-x64.zip',
      'my_app-1.2.3+3-windows-x64.zip',
      'my_app-1.2.3+45-windows-x64.zip',
      'my_app-11.2.3+4-windows-x64.zip',
      'my_app-1.2.30-macos.zip',
      'my_app-1.2.3.5-setup.exe',
      '1.2.3+4/my_app_1.2.2_amd64.deb',
    ]) {
      expect(
        flutterDesktopPublishIsOfVersion(name, '1.2.3+4'),
        isFalse,
        reason: name,
      );
    }
  });

  test('the packages of a release made before are left out', () async {
    var app = await Directory.systemTemp.createTemp('desktop_publish_test');
    addTearDown(() => app.delete(recursive: true));
    var dir = join(app.path, 'build', 'desktop_release');
    await Directory(dir).create(recursive: true);
    for (var name in [
      'my_app-1.0.0+1-linux-x64.tar.gz',
      'my_app_1.0.0+1_amd64.deb',
      'my_app-1.1.0+2-linux-x64.tar.gz',
      'my_app_1.1.0+2_amd64.deb',
    ]) {
      await File(join(dir, name)).writeAsString(name);
    }
    expect(flutterDesktopPublishVersionOf(dir), isNull);
    var pubspec = File(join(app.path, 'pubspec.yaml'));
    await pubspec.writeAsString('name: my_app\n');
    expect(flutterDesktopPublishVersionOf(dir), isNull);
    await pubspec.writeAsString('name: my_app\nversion: 1.1.0+2\n');
    expect(flutterDesktopPublishVersionOf(dir), '1.1.0+2');

    expect(await flutterDesktopPublishFiles(dir), hasLength(4));

    // dart run tekartik_flutter_build:desktop_publish, in the app.
    var result =
        await Shell(
          verbose: false,
          workingDirectory: app.path,
          environment: ShellEnvironment()..vars['GITHUB_STEP_SUMMARY'] = '',
        ).runExecutableArguments(Platform.resolvedExecutable, [
          absolute(join('bin', 'desktop_publish.dart')),
        ]);
    var lines = result.outLines.toList();
    expect(lines.first, contains('2 files to publish'));
    expect(lines.first, contains('version 1.1.0+2'));
    expect(lines.skip(1).map((line) => line.trim().split(' ').first), [
      'my_app-1.1.0+2-linux-x64.tar.gz',
      'my_app_1.1.0+2_amd64.deb',
    ]);
  }, timeout: const Timeout(Duration(minutes: 2)));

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
