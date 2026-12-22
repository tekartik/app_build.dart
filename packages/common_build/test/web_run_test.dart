@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_common_build/web_run.dart';
import 'package:test/test.dart';

void main() {
  for (var compiler in WebRunCompiler.values) {
    group(compiler.name, () {
      test('main completes, its prints and args come back', () async {
        var out = <String>[];
        await webRun(
          'test/web_run/ok_main.dart',
          compiler: compiler,
          args: ['a b', r'c$'],
          chromeArguments: ['--mute-audio'],
          onOut: out.add,
        );
        expect(out, ['hello a b,c\$', 'done']);
      });

      test('every line printed comes back, the last ones too', () async {
        var out = <String>[];
        await webRun(
          'test/web_run/burst_main.dart',
          compiler: compiler,
          onOut: out.add,
        );
        expect(out, [for (var i = 0; i < 2000; i++) 'line $i']);
      });

      test('main throws', () async {
        await expectLater(
          webRun(
            'test/web_run/throw_main.dart',
            compiler: compiler,
            onErr: (_) {},
          ),
          throwsA(
            isA<WebRunException>().having(
              (e) => e.message,
              'message',
              contains('failed on purpose'),
            ),
          ),
        );
      });
    }, timeout: const Timeout(Duration(minutes: 2)));
  }

  test('runs at once, of scripts with the same name', () async {
    var runs = Directory(
      join('.dart_tool', 'tekartik_common_build', 'web_run'),
    );
    Set<String> folders() => runs.existsSync()
        ? {for (var entry in runs.listSync()) entry.path}
        : const {};
    var before = folders();
    Future<List<String>> run(String script, String arg) async {
      var out = <String>[];
      await webRun(
        script,
        args: [arg],
        chromeArguments: ['--mute-audio'],
        timeout: const Duration(seconds: 60),
        onOut: out.add,
      );
      return out;
    }

    expect(
      await Future.wait([
        run('test/web_run/ok_main.dart', '1'),
        run('test/web_run/other/ok_main.dart', '2'),
      ]),
      [
        ['hello 1', 'done'],
        ['other 2'],
      ],
    );
    // Nothing left behind.
    expect(folders().difference(before), isEmpty);
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('an error escaping main', () async {
    await expectLater(
      webRun(
        'test/web_run/uncaught_main.dart',
        onErr: (_) {},
        timeout: const Duration(seconds: 60),
      ),
      throwsA(
        isA<WebRunException>().having(
          (e) => e.message,
          'message',
          contains('escaped on purpose'),
        ),
      ),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('a script that does not compile', () async {
    await expectLater(
      webRun('test/web_run/missing_main.dart'),
      throwsA(isA<WebRunException>()),
    );
  });

  test('files served next to the page', () async {
    var out = <String>[];
    await webRun(
      'test/web_run/fetch_main.dart',
      files: {'data/hello.txt': 'test/web_run/hello.txt'},
      onOut: out.add,
    );
    expect(out, ['served next to the page']);
    for (var served in [
      'index.html',
      'main.dart.js',
      'main.wasm',
      '../x',
      '/x',
    ]) {
      await expectLater(
        webRun(
          'test/web_run/fetch_main.dart',
          files: {served: 'test/web_run/hello.txt'},
        ),
        throwsA(isA<WebRunException>()),
      );
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
