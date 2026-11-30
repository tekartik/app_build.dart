import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';

/// A Chrome started with its DevTools port open, in a temporary profile, run
/// by a process_run [Shell] until [close] (internal to `HeadlessChrome` and
/// `DevToolsChrome`).
class ChromeProcess {
  ChromeProcess._(
    this._shell,
    this._process,
    this._done,
    this._profile,
    this.port,
  );

  final Shell _shell;
  final Process _process;
  final Future<void> _done;
  final Directory _profile;

  /// The DevTools port.
  final int port;

  /// Starts [executable] with the DevTools defaults then [arguments], opening
  /// about:blank, in [environment] when given (instead of the parent one),
  /// in a temporary profile named after [profilePrefix].
  static Future<ChromeProcess> start({
    required String executable,
    List<String> arguments = const [],
    Map<String, String>? environment,
    String profilePrefix = 'cdp_chrome_',
  }) async {
    var profile = await Directory.systemTemp.createTemp(profilePrefix);
    // Quiet (no command line, no output) and nothing kept of Chrome's logs.
    var shell = Shell(
      options: ShellOptions(
        verbose: false,
        noStdoutResult: true,
        noStderrResult: true,
        environment: environment,
        includeParentEnvironment: environment == null,
      ),
    );
    var exited = false;
    Process? process;
    var done = shell
        .runExecutableArguments(executable, [
          // Chrome picks the port and writes it in DevToolsActivePort.
          '--remote-debugging-port=0',
          '--user-data-dir=${profile.path}',
          '--no-first-run',
          '--no-default-browser-check',
          ...arguments,
          'about:blank',
        ], onProcess: (started) => process = started)
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() => exited = true);
    var portFile = File(join(profile.path, 'DevToolsActivePort'));
    // A first start on a busy machine is slow: 10 seconds were not enough
    // for two Chromes started together on a GitHub runner.
    const portWait = Duration(seconds: 30);
    var stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed < portWait && !exited) {
      if (portFile.existsSync()) {
        int? port;
        try {
          port = int.tryParse((await portFile.readAsLines()).firstOrNull ?? '');
        } on FileSystemException {
          // Chrome is still writing it: on Windows the file cannot be opened
          // meanwhile ("being used by another process"). Read at the next
          // turn.
        }
        if (port != null && process != null) {
          return ChromeProcess._(shell, process!, done, profile, port);
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    var reason = exited ? 'it exited' : 'waited ${portWait.inSeconds} s';
    shell.kill();
    await done;
    await profile.delete(recursive: true);
    throw StateError('$executable did not open its DevTools port ($reason)');
  }

  Future<Object?> _getJson(String path) async {
    var client = HttpClient();
    try {
      var request = await client.getUrl(
        Uri.parse('http://127.0.0.1:$port/json/$path'),
      );
      var response = await request.close();
      return jsonDecode(await response.transform(utf8.decoder).join());
    } finally {
      client.close();
    }
  }

  /// The targets (pages, workers...) as `/json/list` describes them.
  Future<List<Map<String, Object?>>> targets() async =>
      ((await _getJson('list')) as List).cast<Map<String, Object?>>();

  /// The browser DevTools web socket url.
  Future<String> browserWebSocketUrl() async =>
      ((await _getJson('version')) as Map)['webSocketDebuggerUrl'] as String;

  /// Stops Chrome and deletes its profile.
  Future<void> close() async {
    _shell.kill();
    await _done;
    // The run ends at the kill, the profile is free once Chrome has exited.
    await _process.exitCode;
    try {
      await _profile.delete(recursive: true);
    } catch (_) {
      // Chrome may still hold a file for a moment: a temp folder left.
    }
  }
}
