import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_firebase_build/flutterfire_configure.dart';
import 'package:test/test.dart';

/// [path] as the options keep it, absolute and normalized: unchanged on
/// Linux and macOS, `D:\tmp\my_app` for `/tmp/my_app` on Windows (the drive
/// of the current folder).
String _abs(String path) => normalize(absolute(path));

void main() {
  group('FirebaseFlutterProjectOptions', () {
    test('defaults', () {
      var options = FirebaseFlutterProjectOptions(
        projectId: 'my-project',
        path: '/tmp/my_app',
      );
      expect(options.projectId, 'my-project');
      expect(options.path, _abs('/tmp/my_app'));
      expect(options.platforms, isEmpty);
      expect(options.firebaseOptionsFile, 'lib/firebase_options.dart');
    });

    test('path defaults to the current directory', () {
      expect(
        FirebaseFlutterProjectOptions(projectId: 'p').path,
        normalize(absolute('.')),
      );
    });

    test('copyWith', () {
      var options = FirebaseFlutterProjectOptions(
        projectId: 'my-project',
        path: '/tmp/my_app',
        platforms: ['web'],
      ).copyWith(firebaseOptionsFile: 'lib/firebase_options_dev.dart');
      expect(options.projectId, 'my-project');
      expect(options.path, _abs('/tmp/my_app'));
      expect(options.platforms, ['web']);
      expect(options.firebaseOptionsFile, 'lib/firebase_options_dev.dart');
    });
  });

  group('FirebaseFlutterProjectBuilder', () {
    test(
      'configure runs flutterfire with the folder of firebase first',
      () async {
        // flutterfire calls firebase, whose #!/usr/bin/env node must find
        // the node beside it, not one earlier in the PATH.
        var top = await Directory.systemTemp.createTemp('flutterfire_');
        addTearDown(() => top.delete(recursive: true));
        var seen = join(top.path, 'path.txt');
        String stub(String folder, String name, String script) {
          File(join(top.path, folder, name))
            ..parent.createSync(recursive: true)
            ..writeAsStringSync('#!/bin/sh\n$script\n');
          return join(top.path, folder);
        }

        var flutterfireBin = stub(
          'flutterfire_bin',
          'flutterfire',
          'echo "\$PATH" > ${shellArgument(seen)}',
        );
        var nodeBin = stub('node_bin', 'node', '');
        var firebaseBin = stub('firebase_bin', 'firebase', '');
        for (var bin in [flutterfireBin, nodeBin, firebaseBin]) {
          await run('chmod -R +x ${shellArgument(bin)}');
        }
        shellEnvironment = ShellEnvironment.empty()
          ..paths.addAll([flutterfireBin, nodeBin, firebaseBin]);
        addTearDown(() => shellEnvironment = null);
        var app = Directory(join(top.path, 'app'))..createSync();
        await FirebaseFlutterProjectBuilder(
          options: FirebaseFlutterProjectOptions(
            projectId: 'demo-project',
            path: app.path,
          ),
        ).configure();
        expect(
          File(seen).readAsStringSync().trim().split(':').first,
          firebaseBin,
        );
      },
      skip: Platform.isWindows ? 'posix shell stubs' : false,
    );

    test('flavor', () {
      expect(
        FirebaseFlutterProjectBuilder.flavorFirebaseOptionsFile('dev'),
        'lib/firebase_options_dev.dart',
      );
      var builder = FirebaseFlutterProjectBuilder.flavor(
        projectId: 'my-project-dev',
        flavor: 'dev',
        path: '/tmp/my_app',
        platforms: ['web'],
      );
      expect(builder.path, _abs('/tmp/my_app'));
      expect(builder.options.projectId, 'my-project-dev');
      expect(builder.options.platforms, ['web']);
      expect(
        builder.options.firebaseOptionsFile,
        'lib/firebase_options_dev.dart',
      );
      expect(
        builder.configureCommand(),
        'flutterfire configure --project=my-project-dev --platforms=web'
        ' --out=lib/firebase_options_dev.dart --overwrite-firebase-options',
      );
    });

    test('path comes from the options', () {
      var builder = FirebaseFlutterProjectBuilder(
        options: FirebaseFlutterProjectOptions(
          projectId: 'my-project',
          path: '/tmp/my_app',
        ),
      );
      expect(builder.path, _abs('/tmp/my_app'));
    });

    test('configure command, every platform, default file', () {
      expect(
        FirebaseFlutterProjectBuilder(
          options: FirebaseFlutterProjectOptions(projectId: 'my-project'),
        ).configureCommand(),
        'flutterfire configure --project=my-project'
        ' --out=lib/firebase_options.dart --overwrite-firebase-options',
      );
    });

    test('configure command, one flavor file, web only, no prompt', () {
      expect(
        FirebaseFlutterProjectBuilder(
          options: FirebaseFlutterProjectOptions(
            projectId: 'my-project-prod',
            platforms: ['web'],
            firebaseOptionsFile: 'lib/firebase_options_prod.dart',
          ),
        ).configureCommand(yes: true),
        'flutterfire configure --project=my-project-prod --platforms=web'
        ' --out=lib/firebase_options_prod.dart --overwrite-firebase-options'
        ' --yes',
      );
    });

    test('configure command, several platforms, no overwrite', () {
      expect(
        FirebaseFlutterProjectBuilder(
          options: FirebaseFlutterProjectOptions(
            projectId: 'p',
            platforms: ['android', 'ios', 'web'],
          ),
        ).configureCommand(overwrite: false),
        'flutterfire configure --project=p --platforms=android,ios,web'
        ' --out=lib/firebase_options.dart',
      );
    });
  });
}
