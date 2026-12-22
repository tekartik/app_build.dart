import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';

/// A process speaking the `flutter run --machine` protocol, for
/// `flutter_run_machine_test.dart`: `<mode> <folder>`, writes its pid in
/// `<folder>/<mode>.pid` first.
///
/// - `child`: only waits;
/// - `building`: starts a `child` and tells nothing;
/// - `no_debug_port`: the app started without `app.debugPort`, stopped by
///   `app.stop` (`<folder>/stopped` written);
/// - `exit`: the app started, then the process exits (3);
/// - `ok`: the app started, its debug port, hot reload and stop.
Future<void> main(List<String> args) async {
  var [mode, dir] = args;
  // Never left behind by a failing test.
  Future<void>.delayed(const Duration(minutes: 2), () => exit(4));

  void event(String name, Map<String, Object?> params) => stdout.writeln(
    jsonEncode([
      {'event': name, 'params': params},
    ]),
  );
  Future<void> writePid() async {
    var file = File(join(dir, '$mode.pid'));
    await file.writeAsString('$pid', flush: true);
  }

  if (mode == 'child' || mode == 'building') {
    if (mode == 'building') {
      Shell(verbose: false).runExecutableArguments(
        Platform.resolvedExecutable,
        [Platform.script.toFilePath(), 'child', dir],
      ).ignore();
    }
    await writePid();
    return;
  }

  await writePid();
  event('app.start', {'appId': 'app1'});
  if (mode == 'ok') {
    event('app.debugPort', {'appId': 'app1', 'wsUri': 'ws://127.0.0.1:1/ws'});
  }
  event('app.started', {'appId': 'app1'});
  if (mode == 'exit') {
    await stdout.flush();
    exit(3);
  }
  var lines = stdin.transform(utf8.decoder).transform(const LineSplitter());
  await for (var line in lines) {
    var request = (jsonDecode(line) as List).single as Map;
    stdout.writeln(
      jsonEncode([
        {
          'id': request['id'],
          'result': {'code': 0},
        },
      ]),
    );
    if (request['method'] == 'app.stop') {
      await File(join(dir, 'stopped')).writeAsString('${request['params']}');
      await stdout.flush();
      exit(0);
    }
  }
}
