@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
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

  group('firebaseCliEnvironment', () {
    test('the folder of firebase comes first', () async {
      // firebase in the second folder of the PATH: the node of the first
      // one would run it (#!/usr/bin/env node).
      var first = join(top.path, 'first');
      var bin = join(top.path, 'bin');
      write(join('first', 'node'), '');
      write(join('bin', 'firebase'), '#!/bin/sh\n');
      await run('chmod +x ${shellArgument(join(bin, 'firebase'))}');
      var environment = ShellEnvironment.empty()..paths.addAll([first, bin]);
      var cli = firebaseCliEnvironment(environment: environment);
      expect(cli.paths, [bin, first]);
      // The environment given is left as it was.
      expect(environment.paths, [first, bin]);
    });

    test('without firebase, the same paths', () {
      var first = join(top.path, 'first');
      var environment = ShellEnvironment.empty()..paths.add(first);
      expect(firebaseCliEnvironment(environment: environment).paths, [first]);
    });
  });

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
