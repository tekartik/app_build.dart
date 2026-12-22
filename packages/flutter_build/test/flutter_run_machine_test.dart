@TestOn('vm')
library;

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_flutter_build/flutter_run_machine.dart';
import 'package:tekartik_flutter_build/src/flutter_run/flutter_run_machine.dart'
    show startFlutterRunMachine;
import 'package:test/test.dart';

void main() {
  // On a process speaking the protocol (flutter_run/fake_run_machine.dart),
  // not on flutter.
  group('start', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('flutter_run_machine_test');
    });
    tearDown(() => dir.delete(recursive: true));

    Future<FlutterRunMachine> start(
      String mode, {
      Duration timeout = const Duration(minutes: 1),
      Duration debugPortTimeout = const Duration(minutes: 1),
    }) => startFlutterRunMachine(
      executable: Platform.resolvedExecutable,
      executableArguments: [
        absolute(join('test', 'flutter_run', 'fake_run_machine.dart')),
        mode,
        dir.path,
      ],
      appDir: dir.path,
      deviceId: 'fake',
      timeout: timeout,
      debugPortTimeout: debugPortTimeout,
    );
    Future<bool> isRunning(String mode) async => ShellProcesses.isRunning(
      int.parse(await File(join(dir.path, '$mode.pid')).readAsString()),
    );

    test('started, hot reload, stop', () async {
      var run = await start('ok');
      expect(run.vmServiceUri, 'ws://127.0.0.1:1/ws');
      expect(await isRunning('ok'), isTrue);
      await run.hotReload();
      await run.stop();
      expect(await isRunning('ok'), isFalse);
      expect(File(join(dir.path, 'stopped')).existsSync(), isTrue);
    });

    test('still building at the timeout: killed, its build too', () async {
      await expectLater(
        start('building', timeout: const Duration(seconds: 10)),
        throwsA(isA<TimeoutException>()),
      );
      expect(await isRunning('building'), isFalse);
      expect(await isRunning('child'), isFalse);
    });

    test('started without a debug port: the app is stopped', () async {
      await expectLater(
        start('no_debug_port', debugPortTimeout: const Duration(seconds: 1)),
        throwsA(isA<TimeoutException>()),
      );
      expect(await isRunning('no_debug_port'), isFalse);
      expect(
        await File(join(dir.path, 'stopped')).readAsString(),
        '{appId: app1}',
      );
    });

    test('exits before its debug port: told at once', () async {
      var stopwatch = Stopwatch()..start();
      await expectLater(
        start('exit'),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('flutter run exited (3)'),
          ),
        ),
      );
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 50)));
      expect(await isRunning('exit'), isFalse);
    });

    test('a command that does not exist', () async {
      await expectLater(
        startFlutterRunMachine(
          executable: join(dir.path, 'missing'),
          executableArguments: [],
          appDir: dir.path,
          deviceId: 'fake',
        ),
        throwsA(anything),
      );
    });
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('decodeFlutterMachineLine', () {
    expect(
      decodeFlutterMachineLine(
        '[{"event":"app.debugPort","params":{"appId":"a","wsUri":"ws://x/ws"}}]',
      ),
      {
        'event': 'app.debugPort',
        'params': {'appId': 'a', 'wsUri': 'ws://x/ws'},
      },
    );
    expect(decodeFlutterMachineLine('[{"id":1,"result":{"code":0}}]'), {
      'id': 1,
      'result': {'code': 0},
    });
    expect(decodeFlutterMachineLine('Launching lib/main.dart'), isNull);
    expect(decodeFlutterMachineLine('[{not json}]'), isNull);
  });

  test('decodeFlutterRunDevices', () {
    var devices = decodeFlutterRunDevices('''
Some line before
[
  {"name": "Linux", "id": "linux", "targetPlatform": "linux-x64"},
  {"name": "Chrome", "id": "chrome", "targetPlatform": "web-javascript"},
  {"name": "Pixel", "id": "emulator-5554", "targetPlatform": "android-arm64"},
  {"name": "Mac", "id": "macos", "targetPlatform": "darwin"},
  {"name": "Fuchsia", "id": "f", "targetPlatform": "fuchsia-x64"}
]''');

    expect(devices.map((device) => '$device').toList(), [
      'linux (linux)',
      'chrome (web)',
      'emulator-5554 (android)',
      'macos (macos)',
    ]);
    expect(devices.first.name, 'Linux');
    expect(decodeFlutterRunDevices('no device'), isEmpty);
  });
}
