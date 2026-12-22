@TestOn('vm && !windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:process_run/shell.dart';
import 'package:tekartik_common_build/headless_chrome.dart';
import 'package:tekartik_common_build/src/chrome_profiles.dart';
import 'package:test/test.dart';

/// A tool with an open Chrome stopped or killed, and what is left of it.
void main() {
  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tool_stop_test_');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  /// The profiles in [temp].
  List<Directory> profiles() => temp
      .listSync()
      .whereType<Directory>()
      .where((dir) => p.basename(dir.path).startsWith('cdp_'))
      .toList();

  Future<bool> isListening(int port) async {
    try {
      (await Socket.connect('127.0.0.1', port)).destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  void age(Directory profile, Duration age) {
    Process.runSync('touch', [
      '-d',
      DateTime.now().subtract(age).toUtc().toIso8601String(),
      profile.path,
    ]);
  }

  group(
    'chrome',
    () {
      /// Starts the tool in [temp], sends it [signal] once its Chrome is open:
      /// its exit code and the port of its Chrome.
      Future<({int exitCode, int port})> stopTool(
        ProcessSignal signal, {
        bool signals = false,
      }) async {
        var opened = Completer<int>();
        var lines = ShellLinesController();
        var subscription = lines.stream.listen((line) {
          if (line.startsWith('port ')) {
            opened.complete(int.parse(line.substring(5)));
          }
        });
        var shell = Shell(
          environment: {...Platform.environment, 'TMPDIR': temp.path},
          includeParentEnvironment: false,
          throwOnError: false,
          verbose: false,
          stdout: lines.sink,
        );
        Process? process;
        var run = shell.runExecutableArguments(Platform.resolvedExecutable, [
          '--packages=${(await _packageConfig()).path}',
          p.join('test', 'tool_stop', 'open_chrome.dart'),
          if (signals) 'signals',
        ], onProcess: (started) => process = started);
        try {
          var port = await opened.future.timeout(const Duration(seconds: 50));
          expect(await isListening(port), isTrue);
          process!.kill(signal);
          var exitCode = await process!.exitCode;
          return (exitCode: exitCode, port: port);
        } finally {
          process?.kill(ProcessSignal.sigkill);
          await run;
          await subscription.cancel();
          lines.close();
        }
      }

      for (var (signal, code) in [
        (ProcessSignal.sigterm, 143),
        (ProcessSignal.sigint, 130),
      ]) {
        test('$signal: closed, its profile deleted', () async {
          var stopped = await stopTool(signal, signals: true);
          expect(stopped.exitCode, code);
          expect(await isListening(stopped.port), isFalse);
          expect(profiles(), isEmpty);
        });
      }

      test('killed: closed and deleted by the next one', () async {
        var stopped = await stopTool(ProcessSignal.sigkill);
        expect(await isListening(stopped.port), isTrue);
        var profile = profiles().single;
        // Just used: not yet.
        expect(await deleteLeftoverChromeProfiles(temp: temp), isEmpty);
        age(profile, const Duration(minutes: 2));
        expect(await deleteLeftoverChromeProfiles(temp: temp), [profile.path]);
        expect(await isListening(stopped.port), isFalse);
        expect(profiles(), isEmpty);
      });
    },
    skip: _noChrome(),
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test('the profiles in use or of others stay', () async {
    Future<Directory> profile(String name, {Duration? old}) async {
      var dir = await Directory(p.join(temp.path, name)).create();
      await File(
        p.join(dir.path, 'DevToolsActivePort'),
      ).writeAsString('1\n/devtools/browser/none');
      return dir;
    }

    var ours = await profile('cdp_chrome_ours');
    var lock = await lockChromeProfile(ours);
    var gone = await profile('cdp_screenshot_gone');
    await File(p.join(gone.path, 'cdp_tool_999999999.lock')).create();
    // Without a lock file: an older version.
    var old = await profile('cdp_screenshot_old');
    var recent = await profile('cdp_screenshot_recent');
    var other = await profile('chrome_profile');
    for (var dir in [ours, gone, recent]) {
      age(dir, const Duration(hours: 1));
    }
    for (var dir in [old, other]) {
      age(dir, const Duration(days: 3));
    }
    expect(
      await deleteLeftoverChromeProfiles(temp: temp),
      unorderedEquals([gone.path, old.path]),
    );
    expect(ours.existsSync(), isTrue);
    expect(recent.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
    await lock.close();
  });
}

Object _noChrome() {
  try {
    findChromeExecutable();
    return false;
  } catch (_) {
    return 'Chrome not found';
  }
}

/// The package config of this workspace.
Future<File> _packageConfig() async {
  var dir = Directory.current;
  while (true) {
    var file = File(p.join(dir.path, '.dart_tool', 'package_config.json'));
    if (file.existsSync()) {
      return file;
    }
    dir = dir.parent;
  }
}
