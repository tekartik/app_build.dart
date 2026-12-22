import 'dart:async';
import 'dart:io';

import 'package:dev_build/shell.dart';

import 'tool_stop.dart';

/// A private X display (Xvfb, Linux): a program started in its
/// [environment] opens its windows there, never on the desktop.
class VirtualDisplay {
  VirtualDisplay._(
    this._shell,
    this._done,
    this.number,
    this.width,
    this.height,
  );

  final Shell _shell;
  final Future<void> _done;

  /// The display number, 99 for `:99`.
  final int number;

  /// The screen width, in pixels.
  final int width;

  /// The screen height, in pixels.
  final int height;

  /// The `DISPLAY` value, `:99` for display 99.
  String get display => ':$number';

  /// Whether a virtual display can be started here: Linux with `Xvfb`.
  static bool get isSupported => Platform.isLinux && whichSync('Xvfb') != null;

  /// Starts Xvfb on the first free display from [firstNumber], with a
  /// [width] x [height] screen and no access control (`-ac`, local
  /// connections only: a screenshot tool such as
  /// `import -display :99 -window root shot.png` can attach).
  ///
  /// Throws an [UnsupportedError] when not [isSupported].
  static Future<VirtualDisplay> start({
    int width = 1280,
    int height = 800,
    int firstNumber = 99,
  }) async {
    if (!isSupported) {
      throw UnsupportedError('A virtual display needs Linux and Xvfb');
    }
    for (var number = firstNumber; number < firstNumber + 100; number++) {
      if (File('/tmp/.X$number-lock').existsSync() ||
          File('/tmp/.X11-unix/X$number').existsSync()) {
        continue;
      }
      var shell = Shell(
        options: ShellOptions(
          verbose: false,
          noStdoutResult: true,
          noStderrResult: true,
        ),
      );
      var exited = false;
      var done = shell
          .runExecutableArguments('Xvfb', [
            ':$number',
            '-screen',
            '0',
            '${width}x${height}x24',
            '-nolisten',
            'tcp',
            '-ac',
          ])
          .then<void>((_) {}, onError: (Object _) {})
          .whenComplete(() => exited = true);
      var socket = File('/tmp/.X11-unix/X$number');
      for (var i = 0; i < 100 && !exited; i++) {
        if (socket.existsSync()) {
          var display = VirtualDisplay._(shell, done, number, width, height);
          ToolStop.add(display.close);
          return display;
        }
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      // Taken meanwhile, or failed: the next number.
      shell.kill();
      await done;
    }
    throw StateError('No free X display from :$firstNumber');
  }

  /// [base] (the environment of this process by default) with [display] and
  /// X11 forced: in a Wayland session, a program finding `WAYLAND_DISPLAY`
  /// (Chrome, a GTK app) would open its window on the desktop.
  Map<String, String> environment([Map<String, String>? base]) =>
      Map<String, String>.of(base ?? Platform.environment)
        ..remove('WAYLAND_DISPLAY')
        ..['DISPLAY'] = display
        ..['XDG_SESSION_TYPE'] = 'x11'
        ..['GDK_BACKEND'] = 'x11';

  /// Stops Xvfb.
  Future<void> close() async {
    _shell.kill();
    await _done;
    ToolStop.remove(close);
  }
}
