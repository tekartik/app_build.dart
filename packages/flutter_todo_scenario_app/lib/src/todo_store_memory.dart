import 'dart:async';

import 'todo_model.dart';
import 'todo_store.dart';

/// A [TodoStore] in memory, for tests and as the reference of what a store
/// does. Its data is kept until [delete], across [close] and [open].
class TodoStoreMemory implements TodoStore {
  final _lists = <int, String>{};
  final _tasks = <int, Task>{};
  var _lastId = 0;
  var _created = false;
  var _open = false;

  @override
  String get path => 'memory';

  @override
  bool get isOpen => _open;

  @override
  Stream<void>? get externalChanges => null;

  @override
  Future<void> reload() async {}

  @override
  Future<bool> open() async {
    _open = true;
    if (_created) {
      return false;
    }
    _created = true;
    return true;
  }

  @override
  Future<void> close() async {
    _open = false;
  }

  @override
  Future<void> delete() async {
    await close();
    _lists.clear();
    _tasks.clear();
    _lastId = 0;
    _created = false;
  }

  void _checkOpen() {
    if (!_open) {
      throw StateError('store not open');
    }
  }

  TodoList _list(int id) {
    var tasks = _tasks.values.where((task) => task.listId == id);
    return TodoList(
      id: id,
      name: _lists[id]!,
      taskCount: tasks.length,
      doneCount: tasks.where((task) => task.done).length,
    );
  }

  @override
  Future<List<TodoList>> getLists() async {
    _checkOpen();
    return [for (var id in _lists.keys) _list(id)]
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<TodoList?> getList(int id) async {
    _checkOpen();
    return _lists.containsKey(id) ? _list(id) : null;
  }

  @override
  Future<List<Task>> getTasks(int listId) async {
    _checkOpen();
    return [
      for (var task in _tasks.values)
        if (task.listId == listId) task,
    ];
  }

  @override
  Future<int> addList(String name) async {
    _checkOpen();
    var id = ++_lastId;
    _lists[id] = name;
    return id;
  }

  @override
  Future<void> deleteList(int id) async {
    _checkOpen();
    _lists.remove(id);
    _tasks.removeWhere((_, task) => task.listId == id);
  }

  @override
  Future<int> addTask(int listId, String title) async {
    _checkOpen();
    var id = ++_lastId;
    _tasks[id] = Task(id: id, listId: listId, title: title, done: false);
    return id;
  }

  @override
  Future<void> setTaskDone(int id, bool done) async {
    _checkOpen();
    var task = _tasks[id];
    if (task != null) {
      _tasks[id] = Task(
        id: id,
        listId: task.listId,
        title: task.title,
        done: done,
      );
    }
  }

  @override
  Future<void> deleteTask(int id) async {
    _checkOpen();
    _tasks.remove(id);
  }

  /// Nothing to hold in memory: the task is written, as a transaction
  /// committed at once would.
  @override
  Future<void> holdWrite(int listId) async {
    await addTask(listId, todoHeldTaskTitle);
  }
}
