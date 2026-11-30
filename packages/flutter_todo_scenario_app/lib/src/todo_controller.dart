import 'dart:async';

import 'todo_model.dart';
import 'todo_store.dart';

/// The todo data of the app, on a [TodoStore]: the demo data of a new
/// store, the streams the pages listen to, the state the scenario tool
/// reads.
class TodoController {
  /// The storage implementation.
  final TodoStore store;

  final _changes = StreamController<void>.broadcast();
  StreamSubscription<void>? _externalChanges;

  /// Called after each change made through this object, not after a
  /// [refresh]: the web app tells its other tabs.
  void Function()? onLocalChange;

  /// True once [holdWrite] has written its task: the store may then be
  /// locked until a restart, it is not read while held.
  bool get writeHeld => _writeHeld;
  var _writeHeld = false;

  /// The todo data of [store], not opened yet.
  TodoController(this.store);

  /// True while the store is open.
  bool get isOpen => store.isOpen;

  /// Opens the store, adding [todoDemoData] when it was just created.
  Future<void> open() async {
    if (await store.open()) {
      await todoStoreAddDemoData(store);
    }
    _externalChanges ??= store.externalChanges?.listen((_) => refresh());
  }

  /// Closes the store.
  Future<void> close() async {
    await _externalChanges?.cancel();
    _externalChanges = null;
    await store.close();
  }

  /// Deletes the store and creates it again with the demo data.
  Future<void> reset() async {
    await close();
    await store.delete();
    await open();
    _changed();
  }

  void _changed() {
    _changes.add(null);
    onLocalChange?.call();
  }

  /// The data was changed by someone else (another tab of the web app): the
  /// store loads the changes when it keeps a copy in memory, then the
  /// streams read again.
  Future<void> refresh() async {
    if (isOpen && !writeHeld) {
      await store.reload();
      _changes.add(null);
    }
  }

  /// Adds a todo list, returns its id.
  Future<int> addList(String name) async {
    var id = await store.addList(name);
    _changed();
    return id;
  }

  /// Deletes a todo list and its tasks.
  Future<void> deleteList(int id) async {
    await store.deleteList(id);
    _changed();
  }

  /// Adds a task to a list, returns its id.
  Future<int> addTask(int listId, String title) async {
    var id = await store.addTask(listId, title);
    _changed();
    return id;
  }

  /// Marks a task as done or to do.
  Future<void> setTaskDone(int id, bool done) async {
    await store.setTaskDone(id, done);
    _changed();
  }

  /// Deletes a task.
  Future<void> deleteTask(int id) async {
    await store.deleteTask(id);
    _changed();
  }

  /// Starts a write that never completes, in the first list
  /// ([TodoStore.holdWrite]).
  Future<void> holdWrite() async {
    var listId = (await store.getLists()).first.id;
    await store.holdWrite(listId);
    _writeHeld = true;
  }

  /// Emits [read] now and after each change.
  Stream<T> _onChange<T>(Future<T> Function() read) {
    late StreamController<T> controller;
    StreamSubscription<void>? subscription;
    Future<void> send() async {
      var value = await read();
      if (!controller.isClosed) {
        controller.add(value);
      }
    }

    controller = StreamController<T>(
      onListen: () {
        send();
        subscription = _changes.stream.listen((_) => send());
      },
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  /// Todo lists, updated on changes.
  Stream<List<TodoList>> onLists() => _onChange(store.getLists);

  /// A todo list, updated on changes (null once deleted).
  Stream<TodoList?> onList(int id) => _onChange(() => store.getList(id));

  /// Tasks of a list, updated on changes.
  Stream<List<Task>> onTasks(int listId) =>
      _onChange(() => store.getTasks(listId));

  /// Lists and their tasks, for the scenario tool.
  Future<Map<String, Object?>> state() async {
    var lists = await store.getLists();
    return {
      'path': store.path,
      'lists': [
        for (var list in lists)
          {
            ...list.toJson(),
            'tasks': [
              for (var task in await store.getTasks(list.id)) task.toJson(),
            ],
          },
      ],
    };
  }
}
