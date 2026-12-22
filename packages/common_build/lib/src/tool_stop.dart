import 'dart:async';
import 'dart:io';

/// What a command line tool undoes when it is stopped (internal): the
/// signals are watched while there is something to undo only, a watched
/// signal keeps the tool running.
abstract final class ToolStop {
  static final _actions = <Future<void> Function()>[];
  static final _subscriptions = <StreamSubscription<ProcessSignal>>[];
  static var _enabled = false;
  static var _stopping = false;

  /// How long the actions may take.
  static const _timeout = Duration(seconds: 10);

  /// Watches the signals from now on. A library never does it by itself: they
  /// are its host's.
  static void enable() {
    _enabled = true;
    _update();
  }

  /// Calls [action] when the tool is stopped, until [remove].
  static void add(Future<void> Function() action) {
    _actions.add(action);
    _update();
  }

  /// Forgets [action], done.
  static void remove(Future<void> Function() action) {
    _actions.remove(action);
    _update();
  }

  static void _update() {
    var watched = _subscriptions.isNotEmpty;
    if (_enabled && _actions.isNotEmpty) {
      if (!watched) {
        _watch(ProcessSignal.sigint, 130);
        if (!Platform.isWindows) {
          _watch(ProcessSignal.sigterm, 143);
        }
      }
    } else if (watched && !_stopping) {
      for (var subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
      _subscriptions.clear();
    }
  }

  static void _watch(ProcessSignal signal, int code) {
    _subscriptions.add(
      signal.watch().listen((_) async {
        if (_stopping) {
          // Asked twice: at once.
          exit(code);
        }
        _stopping = true;
        try {
          await Future.wait([
            for (var action in _actions.reversed.toList()) action(),
          ]).timeout(_timeout);
        } catch (_) {
          // Stopped all the same.
        }
        exit(code);
      }),
    );
  }
}

/// For the `main` of a command line tool: when it is stopped (Ctrl+C, the
/// stop button of an IDE), the Chromes it opened are closed and their
/// profiles deleted, then it ends with the usual code (130, 143).
///
/// The signals are watched while a Chrome is open only. A tool that watches
/// them itself closes its Chromes there instead. Windows has Ctrl+C only.
void closeChromeOnSignal() => ToolStop.enable();
