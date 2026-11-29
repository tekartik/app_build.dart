@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_flutter_build/app_build.dart';
import 'package:test/test.dart';

/// The build config `flutter build web` writes in `flutter_bootstrap.js`.
String _bootstrap({required bool localEngine}) =>
    '_flutter.buildConfig = {"engineRevision":"abc","builds":[]'
    '${localEngine ? ',"useLocalCanvasKit":true' : ''}};\n';

void main() {
  late Directory top;
  late String buildFolder;

  setUp(() async {
    top = await Directory.systemTemp.createTemp('web_build_engine_');
    buildFolder = join(top.path, 'build', 'web');
  });

  tearDown(() async {
    await top.delete(recursive: true);
  });

  /// A fake web build: index.html, main.dart.js, an unlisted file, the
  /// engine (two files), its bootstrap and, when [deployYaml], its copy
  /// rules.
  void writeBuild({required bool localEngine, String? deployYaml}) {
    void write(String path, String content) {
      File(join(buildFolder, path))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
    }

    write('index.html', '<html></html>');
    write('main.dart.js', 'main');
    write('unlisted.txt', 'unlisted');
    write('flutter_bootstrap.js', _bootstrap(localEngine: localEngine));
    write(join('canvaskit', 'canvaskit.wasm'), 'wasm');
    write(join('canvaskit', 'chromium', 'canvaskit.wasm'), 'chromium');
    if (deployYaml != null) {
      write('deploy.yaml', deployYaml);
    }
  }

  const listedYaml = '''
files:
  - index.html
  - main.dart.js
  - flutter_bootstrap.js
''';

  Future<String> buildToDeploy() async {
    final builder = FlutterWebAppBuilder(
      options: FlutterWebAppOptions(path: top.path, deployDir: 'deploy'),
    );
    await builder.buildToDeploy();
    return join(top.path, 'deploy');
  }

  bool deployed(String deployDir, String path) =>
      File(join(deployDir, path)).existsSync();

  test('flutterWebBuildUsesLocalEngine', () {
    expect(flutterWebBuildUsesLocalEngine(buildFolder), isFalse);
    writeBuild(localEngine: true);
    expect(flutterWebBuildUsesLocalEngine(buildFolder), isTrue);
    writeBuild(localEngine: false);
    expect(flutterWebBuildUsesLocalEngine(buildFolder), isFalse);
  });

  test(
    'deploy.yaml without the engine: the local engine deployed too',
    () async {
      writeBuild(localEngine: true, deployYaml: listedYaml);
      final deployDir = await buildToDeploy();
      expect(deployed(deployDir, 'index.html'), isTrue);
      expect(deployed(deployDir, 'unlisted.txt'), isFalse);
      expect(deployed(deployDir, join('canvaskit', 'canvaskit.wasm')), isTrue);
      expect(
        deployed(deployDir, join('canvaskit', 'chromium', 'canvaskit.wasm')),
        isTrue,
      );
    },
  );

  test('engine from the CDN: not deployed', () async {
    writeBuild(localEngine: false, deployYaml: listedYaml);
    final deployDir = await buildToDeploy();
    expect(deployed(deployDir, 'index.html'), isTrue);
    expect(Directory(join(deployDir, 'canvaskit')).existsSync(), isFalse);
  });

  test('deploy.yaml listing part of the engine: kept as listed', () async {
    writeBuild(
      localEngine: true,
      deployYaml: '$listedYaml  - canvaskit/chromium/\n',
    );
    final deployDir = await buildToDeploy();
    expect(
      deployed(deployDir, join('canvaskit', 'chromium', 'canvaskit.wasm')),
      isTrue,
    );
    expect(deployed(deployDir, join('canvaskit', 'canvaskit.wasm')), isFalse);
  });

  test('no deploy.yaml: the whole build, engine included', () async {
    writeBuild(localEngine: true);
    final deployDir = await buildToDeploy();
    expect(deployed(deployDir, 'unlisted.txt'), isTrue);
    expect(deployed(deployDir, join('canvaskit', 'canvaskit.wasm')), isTrue);
  });
}
