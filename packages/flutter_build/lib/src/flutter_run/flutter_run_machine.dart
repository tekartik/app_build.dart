import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:process_run/shell.dart';

/// Decodes a `flutter run --machine` stdout line: a JSON array with one
/// event or response, null for any other output.
Map<String, Object?>? decodeFlutterMachineLine(String line) {
  line = line.trim();
  if (!line.startsWith('[{') || !line.endsWith('}]')) {
    return null;
  }
  try {
    var decoded = jsonDecode(line);
    if (decoded is List && decoded.length == 1 && decoded.first is Map) {
      return (decoded.first as Map).cast<String, Object?>();
    }
  } on FormatException catch (_) {}
  return null;
}

/// A debug app launched with `flutter run --machine`, controlled through the
/// daemon protocol on stdin/stdout: hot reload, hot restart and stop.
class FlutterRunMachine {
  /// App package folder.
  final String appDir;

  /// Device id (`linux`, `chrome`, `emulator-5554`...).
  final String deviceId;

  /// Extra `flutter run` arguments.
  final List<String> arguments;

  /// Prints the app logs and the daemon progress.
  final bool verbose;

  late final Process _process;

  /// The input of `flutter run`.
  late final ShellLinesController _input;
  final _started = Completer<void>();
  final _debugPort = Completer<void>();
  final _exited = Completer<int>();
  final _pending = <int, Completer<Object?>>{};
  var _nextId = 1;
  String? _appId;
  String? _vmServiceUri;

  FlutterRunMachine._({
    required this.appDir,
    required this.deviceId,
    required this.arguments,
    required this.verbose,
  });

  /// The VM service (web socket) of the app, known once started.
  String get vmServiceUri =>
      _vmServiceUri ?? (throw StateError('No VM service uri'));

  /// Launches the app and waits until it is started (first build included),
  /// for [timeout] at most.
  ///
  /// When it does not start (a [TimeoutException], a [StateError] when
  /// `flutter run` exits), the app and `flutter run` are stopped before this
  /// throws.
  static Future<FlutterRunMachine> start({
    required String appDir,
    required String deviceId,
    List<String> arguments = const [],
    bool verbose = false,
    Duration timeout = const Duration(minutes: 15),
  }) => startFlutterRunMachine(
    executable: flutterExecutablePath ?? 'flutter',
    executableArguments: ['run', '--machine', '-d', deviceId, ...arguments],
    appDir: appDir,
    deviceId: deviceId,
    arguments: arguments,
    verbose: verbose,
    timeout: timeout,
  );

  void _log(String message) {
    if (verbose) {
      stdout.writeln('  | $message');
    }
  }

  Future<void> _start(
    String executable,
    List<String> executableArguments, {
    required Duration timeout,
    required Duration debugPortTimeout,
  }) async {
    _log('${shellArgument(executable)} ${shellArguments(executableArguments)}');
    var started = Completer<Process>();
    var output = ShellLinesController(encoding: utf8);
    var errors = ShellLinesController(encoding: utf8);
    _input = ShellLinesController(encoding: utf8);
    unawaited(
      Shell(
            workingDirectory: appDir,
            stdin: _input.binaryStream,
            stdout: output.sink,
            stderr: errors.sink,
            verbose: false,
            throwOnError: false,
          )
          .runExecutableArguments(
            executable,
            executableArguments,
            onProcess: started.complete,
          )
          .then<void>(
            (_) {},
            onError: (Object error, StackTrace stackTrace) {
              // It could not start.
              if (!started.isCompleted) {
                started.completeError(error, stackTrace);
              }
            },
          )
          .whenComplete(() {
            output.close();
            errors.close();
            _input.close();
          }),
    );
    _process = await started.future;
    output.stream.listen(_onLine);
    errors.stream.listen((line) => _log('stderr: $line'));
    // Not waited for yet when the process exits before the app is started.
    _debugPort.future.ignore();
    unawaited(
      _process.exitCode.then((code) {
        _exited.complete(code);
        for (var completer in [_started, _debugPort]) {
          if (!completer.isCompleted) {
            completer.completeError(
              StateError('flutter run exited ($code) before the app started'),
            );
          }
        }
        for (var completer in _pending.values) {
          completer.completeError(StateError('flutter run exited ($code)'));
        }
        _pending.clear();
      }),
    );
    try {
      await _started.future.timeout(timeout);
      // On the web the debug port event comes after app.started.
      await _debugPort.future.timeout(debugPortTimeout);
    } catch (_) {
      // The caller gets no object to stop them with.
      await _abort();
      rethrow;
    }
  }

  /// Stops an app that did not start: asked to stop when it is known
  /// (installed on its device, maybe running), `flutter run` and what it
  /// started (a build) killed when still there.
  Future<void> _abort() async {
    if (_exited.isCompleted) {
      return;
    }
    if (_appId != null) {
      try {
        await _requestStop(const Duration(seconds: 10));
        await _exited.future.timeout(const Duration(seconds: 10));
      } catch (e) {
        _log('stop: $e');
      }
    }
    if (!_exited.isCompleted) {
      await ShellProcesses.kill([_process.pid], tree: true);
      await _exited.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => -1,
      );
    }
  }

  void _onLine(String line) {
    var message = decodeFlutterMachineLine(line);
    if (message == null) {
      _log(line);
      return;
    }
    var id = message['id'];
    if (id is int) {
      var completer = _pending.remove(id);
      var error = message['error'];
      if (error != null) {
        completer?.completeError(StateError('$error'));
      } else {
        completer?.complete(message['result']);
      }
      return;
    }
    var params = (message['params'] as Map?)?.cast<String, Object?>() ?? {};
    switch (message['event']) {
      case 'app.start':
        _appId = params['appId'] as String?;
      case 'app.debugPort':
        _vmServiceUri = params['wsUri'] as String?;
        if (!_debugPort.isCompleted) {
          _debugPort.complete();
        }
      case 'app.started':
        if (!_started.isCompleted) {
          _started.complete();
        }
      case 'app.log':
        _log('app: ${params['log']}');
      case 'app.progress':
        var progress = params['message'];
        if (progress != null) {
          _log('$progress');
        }
      case 'daemon.logMessage':
        _log('${params['level']}: ${params['message']}');
    }
  }

  Future<Object?> _request(String method, Map<String, Object?> params) {
    var id = _nextId++;
    var completer = _pending[id] = Completer<Object?>();
    _input.writeln(
      jsonEncode([
        {'id': id, 'method': method, 'params': params},
      ]),
    );
    return completer.future;
  }

  /// Hot restart: the Dart state is reset and `main()` runs again in the same
  /// process.
  Future<void> hotRestart() async {
    var result = await _request('app.restart', {
      'appId': _appId,
      'fullRestart': true,
      'pause': false,
    });
    if (result is Map && result['code'] != 0) {
      throw StateError('Hot restart failed: ${result['message']}');
    }
  }

  /// Hot reload: the changed code is loaded, the Dart state (the open
  /// database, the page shown) is kept.
  Future<void> hotReload() async {
    var result = await _request('app.restart', {
      'appId': _appId,
      'fullRestart': false,
      'pause': false,
    });
    if (result is Map && result['code'] != 0) {
      throw StateError('Hot reload failed: ${result['message']}');
    }
  }

  Future<void> _requestStop(Duration timeout) =>
      _request('app.stop', {'appId': _appId}).timeout(timeout);

  /// Stops the app and `flutter run`.
  Future<void> stop() async {
    if (_exited.isCompleted) {
      return;
    }
    try {
      await _requestStop(const Duration(seconds: 30));
    } catch (e) {
      _log('stop: $e');
    }
    try {
      await _exited.future.timeout(const Duration(seconds: 30));
    } on TimeoutException catch (_) {
      _process.kill();
      await _exited.future;
    }
  }
}

/// [FlutterRunMachine.start] on the command [executable] with
/// [executableArguments], one speaking the `flutter run --machine` protocol:
/// for the tests, not exported by the package.
Future<FlutterRunMachine> startFlutterRunMachine({
  required String executable,
  required List<String> executableArguments,
  required String appDir,
  required String deviceId,
  List<String> arguments = const [],
  bool verbose = false,
  Duration timeout = const Duration(minutes: 15),
  Duration debugPortTimeout = const Duration(minutes: 1),
}) async {
  var run = FlutterRunMachine._(
    appDir: appDir,
    deviceId: deviceId,
    arguments: arguments,
    verbose: verbose,
  );
  await run._start(
    executable,
    executableArguments,
    timeout: timeout,
    debugPortTimeout: debugPortTimeout,
  );
  return run;
}
