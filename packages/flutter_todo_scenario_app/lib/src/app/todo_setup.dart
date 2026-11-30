import 'dart:convert';

import 'package:flutter_driver/driver_extension.dart';
import 'package:material_ui/material_ui.dart';

import '../todo_controller.dart';
import '../todo_store.dart';
import '../ui/todo_app.dart';
import 'todo_tab_changes.dart';

/// True when built with `--dart-define=TODO_DRIVER=true` (the scenario
/// tool).
const todoDriverEnabled = bool.fromEnvironment('TODO_DRIVER');

/// How a variant of the app stores its data.
class TodoAppSetup {
  /// Variant, the name the scenario tool knows it by.
  final String variant;

  /// Implementation used on this platform, shown in the app.
  final String implementation;

  /// The store, not opened yet.
  final TodoStore store;

  /// Setup of [variant].
  TodoAppSetup({
    required this.variant,
    required this.implementation,
    required this.store,
  });
}

TodoAppSetup? _setup;
TodoController? _controller;
String? _openError;

/// To call first in `main()`, before any plugin call.
///
/// With `--dart-define=TODO_DRIVER=true`, enables the flutter_driver
/// extension (it installs its own binding, text input is then emulated)
/// answering `requestData('state')` with the variant and the data.
/// Otherwise initializes the regular binding.
void todoEnsureInitialized() {
  if (todoDriverEnabled) {
    enableFlutterDriverExtension(handler: _driverRequestData);
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
}

Future<String> _driverRequestData(String? message) async {
  if (message != 'state') {
    throw ArgumentError.value(message, 'message', 'unsupported');
  }
  var setup = _setup;
  var controller = _controller;
  var held = controller?.writeHeld ?? false;
  var info = {
    'variant': setup?.variant,
    'implementation': setup?.implementation,
    'held': held,
    // The store could not be opened (held by another tab).
    'openError': ?_openError,
  };
  // The store may be locked while the write is held, and it is closed for a
  // moment during a reset: the tool polls again.
  if (controller == null || !controller.isOpen || held) {
    return jsonEncode({...info, 'ready': controller != null && held});
  }
  try {
    return jsonEncode({...info, 'ready': true, ...await controller.state()});
  } catch (e) {
    return jsonEncode({...info, 'ready': false, 'error': '$e'});
  }
}

/// Opens the store of [setup] (adding the demo data when it is new) and
/// runs the app.
Future<void> runTodoApp(TodoAppSetup setup) async {
  var controller = TodoController(setup.store);
  _setup = setup;
  try {
    await controller.open();
  } catch (e) {
    _openError = '$e';
    rethrow;
  }
  _controller = controller;
  // The tabs of the web app share the data. A store that hears about the
  // changes of the others says so itself; otherwise each tab tells the
  // others after a write, and reads again when told.
  if (setup.store.externalChanges == null) {
    controller.onLocalChange = todoNotifyOtherTabs;
    todoOnOtherTabChange.listen((_) => controller.refresh());
  }
  runApp(TodoApp(setup: setup, controller: controller));
}
