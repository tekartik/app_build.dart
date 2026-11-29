@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_firebase_build/firebase_deploy.dart';
import 'package:test/test.dart';

void main() {
  late Directory top;

  setUp(() async {
    top = await Directory.systemTemp.createTemp('firebase_deploy_');
  });

  tearDown(() async {
    await top.delete(recursive: true);
  });

  void write(String path, String content) {
    File(join(top.path, path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);
  }

  bool deployed(String path) =>
      File(join(top.path, 'deploy', 'public', path)).existsSync();

  Future<void> buildToDeploy(String folder) => firebaseWebAppBuildToDeploy(
    top.path,
    deployDir: 'deploy',
    publicDir: 'public',
    folder: folder,
  );

  test('firebaseWebAppBuildToDeploy deploys the engine a build serves, '
      'left out by its deploy.yaml', () async {
    write(join('build', 'web', 'index.html'), '<html></html>');
    write(
      join('build', 'web', 'flutter_bootstrap.js'),
      '_flutter.buildConfig = {"useLocalCanvasKit":true};',
    );
    write(join('build', 'web', 'canvaskit', 'canvaskit.wasm'), 'wasm');
    write(
      join('build', 'web', 'deploy.yaml'),
      'files:\n  - index.html\n  - flutter_bootstrap.js\n',
    );
    await buildToDeploy('web');
    expect(deployed('index.html'), isTrue);
    expect(deployed(join('canvaskit', 'canvaskit.wasm')), isTrue);
  });

  test(
    'a site that is not a Flutter build (jaspr) is copied as listed',
    () async {
      write(join('build', 'jaspr', 'index.html'), '<html></html>');
      write(join('build', 'jaspr', 'canvaskit', 'other.txt'), 'other');
      write(join('build', 'jaspr', 'deploy.yaml'), 'files:\n  - index.html\n');
      await buildToDeploy('jaspr');
      expect(deployed('index.html'), isTrue);
      expect(
        Directory(join(top.path, 'deploy', 'public', 'canvaskit')).existsSync(),
        isFalse,
      );
    },
  );
}
