import 'dart:async';
import 'dart:convert';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';

/// Default timeout of the driver commands.
const todoDriverTimeout = Duration(seconds: 30);

/// A todo list in the app state.
class TodoStateList {
  /// Id.
  final int id;

  /// Name.
  final String name;

  /// Task count.
  final int taskCount;

  /// Done task count.
  final int doneCount;

  /// Task titles.
  final List<String> taskTitles;

  /// Done task titles.
  final List<String> doneTitles;

  TodoStateList._(Map<String, Object?> map)
    : id = map['id'] as int,
      name = map['name'] as String,
      taskCount = map['taskCount'] as int,
      doneCount = map['doneCount'] as int,
      taskTitles = [
        for (var task in (map['tasks'] as List).cast<Map>())
          task['title'] as String,
      ],
      doneTitles = [
        for (var task in (map['tasks'] as List).cast<Map>())
          if (task['done'] == true) task['title'] as String,
      ];

  @override
  String toString() => '$name ($taskCount tasks, $doneCount done)';
}

/// The app state returned by `requestData('state')`.
class TodoState {
  /// Raw JSON.
  final Map<String, Object?> map;

  /// From the JSON map.
  TodoState(this.map);

  /// Variant name.
  String? get variant => map['variant'] as String?;

  /// Implementation used.
  String? get implementation => map['implementation'] as String?;

  /// True once the store is open.
  bool get ready => map['ready'] == true;

  /// True while a write is held.
  bool get held => map['held'] == true;

  /// The error of the app when it could not open its store (OPFS: held
  /// by another tab), null otherwise.
  String? get openError => map['openError'] as String?;

  /// Where the data is.
  String? get path => map['path'] as String?;

  /// Todo lists (empty while held).
  List<TodoStateList> get lists => [
    for (var list in (map['lists'] as List? ?? const []).cast<Map>())
      TodoStateList._(list.cast<String, Object?>()),
  ];

  /// The list named [name], null if not found.
  TodoStateList? list(String name) {
    for (var list in lists) {
      if (list.name == name) {
        return list;
      }
    }
    return null;
  }

  /// All the task titles.
  List<String> get taskTitles => [for (var list in lists) ...list.taskTitles];
}

/// Drives the todo scenario app through flutter_driver, using the widget ids
/// ([TodoIds]) and `requestData('state')`.
class TodoDriver {
  /// The flutter_driver of the app: of the session (VM service) or of a web
  /// tab (DevTools protocol).
  final FlutterDriver driver;

  /// Drives the app behind [driver].
  TodoDriver.of(this.driver);

  /// The app state.
  Future<TodoState> state() async {
    var data = await driver.requestData('state', timeout: todoDriverTimeout);
    return TodoState((jsonDecode(data) as Map).cast<String, Object?>());
  }

  /// Waits for a state matching [predicate].
  Future<TodoState> waitState(
    bool Function(TodoState state) predicate, {
    String? reason,
    Duration timeout = todoDriverTimeout,
  }) async {
    var stopwatch = Stopwatch()..start();
    while (true) {
      var current = await state();
      if (predicate(current)) {
        return current;
      }
      if (stopwatch.elapsed > timeout) {
        throw TimeoutException(
          'State never matched${reason == null ? '' : ' ($reason)'}: '
          '${current.lists}',
          timeout,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  /// Waits for the store to be open.
  Future<TodoState> waitReady() =>
      waitState((state) => state.ready, reason: 'store open');

  /// Taps the widget [id].
  Future<void> tap(String id) =>
      driver.tap(find.byValueKey(id), timeout: todoDriverTimeout);

  /// Waits for the widget [id].
  Future<void> waitFor(String id) =>
      driver.waitFor(find.byValueKey(id), timeout: todoDriverTimeout);

  /// Back to the previous page.
  Future<void> back() => tap(TodoIds.back);

  Future<void> _enterName(String name) async {
    await tap(TodoIds.nameField);
    await driver.enterText(name, timeout: todoDriverTimeout);
    await tap(TodoIds.dialogOk);
  }

  /// Adds a list from the lists page, returns its id.
  Future<int> addList(String name) async {
    await tap(TodoIds.addList);
    await _enterName(name);
    var state = await waitState(
      (state) => state.list(name) != null,
      reason: 'list $name added',
    );
    return state.list(name)!.id;
  }

  /// Opens the list [name] from the lists page.
  Future<void> openList(String name) async {
    var list = (await state()).list(name)!;
    await tap(TodoIds.list(list.id));
    await waitFor(TodoIds.addTask);
  }

  /// Adds a task from the tasks page.
  Future<void> addTask(String listName, String title) async {
    await tap(TodoIds.addTask);
    await _enterName(title);
    await waitState(
      (state) => state.list(listName)?.taskTitles.contains(title) ?? false,
      reason: 'task $title added',
    );
  }

  /// Toggles the task [title] of [listName] from the tasks page.
  Future<void> toggleTask(String listName, String title) async {
    var before = (await state()).list(listName)!.doneCount;
    var taskId = await _taskId(listName, title);
    await tap(TodoIds.taskDone(taskId));
    await waitState(
      (state) => state.list(listName)!.doneCount != before,
      reason: 'task $title toggled',
    );
  }

  Future<int> _taskId(String listName, String title) async {
    var listMap = ((await state()).map['lists'] as List).cast<Map>().firstWhere(
      (list) => list['name'] == listName,
    );
    var task = (listMap['tasks'] as List).cast<Map>().firstWhere(
      (task) => task['title'] == title,
    );
    return task['id'] as int;
  }

  /// Deletes the current list from the tasks page (back to the lists page).
  Future<void> deleteCurrentList(String name) async {
    await tap(TodoIds.deleteList);
    await tap(TodoIds.dialogOk);
    await waitState(
      (state) => state.list(name) == null,
      reason: 'list $name deleted',
    );
    await waitFor(TodoIds.addList);
  }

  /// Resets the demo data from the menu of the lists page.
  Future<TodoState> reset() async {
    await tap(TodoIds.menu);
    await tap(TodoIds.menuReset);
    return waitState(
      (state) =>
          state.lists.map((list) => list.name).join(',') ==
          todoDemoData.keys.join(','),
      reason: 'demo data after reset',
    );
  }

  /// Holds a write (never completed) from the menu of the lists page.
  Future<void> holdWrite() async {
    await tap(TodoIds.menu);
    await tap(TodoIds.menuHoldWrite);
    await waitFor(TodoIds.heldBanner);
    await waitState((state) => state.held, reason: 'write held');
  }
}
