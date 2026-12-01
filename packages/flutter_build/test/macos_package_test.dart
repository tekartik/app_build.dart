@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_flutter_build/desktop_publish.dart';
import 'package:tekartik_flutter_build/macos_package.dart';
import 'package:test/test.dart';

void main() {
  const info = FlutterMacosPackageInfo(
    name: 'my-app',
    displayName: 'My App',
    version: '1.2.3+4',
    appName: 'my_app',
  );

  test('the names', () {
    expect(info.zipName, 'my-app-1.2.3+4-macos.zip');
    expect(info.dmgName, 'my-app-1.2.3+4-macos.dmg');
    expect(flutterDesktopPublishKeyOf(info.zipName), 'zip');
    expect(flutterDesktopPublishKeyOf(info.dmgName), 'dmg');
    expect(
      flutterMacosReleaseAppDir('app', appName: 'my_app'),
      join(
        'app',
        'build',
        'macos',
        'Build',
        'Products',
        'Release',
        'my_app.app',
      ),
    );
  });

  test('no app bundle: a StateError', () async {
    await expectLater(
      flutterMacosPackage(appDir: 'none.app', info: info, outputDir: 'out'),
      throwsStateError,
    );
  });

  test('a .zip and a .dmg of a fake app', () async {
    var work = await Directory.systemTemp.createTemp('macos_package_test');
    addTearDown(() => work.delete(recursive: true));
    var app = join(work.path, 'my_app.app');
    var executable = File(join(app, 'Contents', 'MacOS', 'my_app'));
    await executable.create(recursive: true);
    await executable.writeAsString('#!/bin/sh\n');
    var files = await flutterMacosPackage(
      appDir: app,
      info: info,
      outputDir: join(work.path, 'out'),
    );
    expect(files.map((file) => file.name), [info.zipName, info.dmgName]);
    for (var file in files) {
      expect(file.size, greaterThan(0));
      expect(file.sha256, hasLength(64));
    }
    // Unzipped: the app as it was.
    var unzipped = join(work.path, 'unzipped');
    await Shell(
      verbose: false,
    ).runExecutableArguments('ditto', ['-x', '-k', files.first.path, unzipped]);
    expect(
      File(
        join(unzipped, 'my_app.app', 'Contents', 'MacOS', 'my_app'),
      ).readAsStringSync(),
      '#!/bin/sh\n',
    );
  }, skip: Platform.isMacOS ? false : 'macOS only (ditto, hdiutil)');
}
