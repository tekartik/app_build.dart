# tekartik_flutter_todo_scenario_app

A small todo app (lists and their tasks) written once on an abstract store,
to run the same app, and the same scenarios, on every implementation of a
storage library.

An experiment implements `TodoStore` on its library (a few dozen lines), and
gets the UI, its widget ids, the flutter_driver hooks and, with
[tekartik_flutter_todo_scenario](../flutter_todo_scenario), the scenarios:
crud, hot reload, hot restart, restart, two tabs of one browser.

```yaml
dependencies:
  tekartik_flutter_todo_scenario_app:
    git:
      url: https://github.com/tekartik/app_build.dart
      path: packages/flutter_todo_scenario_app
```

## The store

`package:tekartik_flutter_todo_scenario_app/todo_store.dart` is pure Dart
(no Flutter import):

```dart
class MyTodoStore implements TodoStore {
  @override
  Future<bool> open() async { ... } // true when just created
  @override
  Future<List<TodoList>> getLists() async { ... } // sorted by name, with counts
  @override
  Future<int> addTask(int listId, String title) async { ... }
  @override
  Future<void> holdWrite(int listId) async { ... } // a write never completed
  // close, delete, getList, getTasks, addList, deleteList, setTaskDone,
  // deleteTask, path, isOpen
}
```

- `open()` returns true when the store was just created: the app then adds
  the demo data (`todoDemoData`) through the store itself.
- No change notification to write: the app knows what it wrote
  (`TodoController`). On the web, the tabs of the app tell each other about
  their writes with a `BroadcastChannel`, unless the store has its own way
  (`externalChanges`, the streams of a library that also emit for the other
  tabs). When a tab is told of a change, `reload()` is called first: a store
  keeping its data in memory loads the changes there (sembast_sqflite:
  `db.checkForChanges()`).
- `holdWrite(listId)` starts a write that never completes (a transaction
  whose callback never returns, a file never closed): the scenarios restart
  the app meanwhile, and check that the store opens and is writable. Whether
  the held task is then there or not depends on the implementation, which
  is what the experiment shows.
- `TodoStoreMemory` is the reference implementation, for tests.

## The app

```dart
import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

Future<void> main() async {
  todoEnsureInitialized(); // first: the driver extension installs a binding
  await runTodoApp(
    TodoAppSetup(
      variant: 'my_variant',
      implementation: 'my storage, this way',
      store: MyTodoStore(),
    ),
  );
}
```

One app can hold several entry points (`lib/main_<variant>.dart`), one per
implementation: the scenario tool runs each with `flutter run -t`.

Built with `--dart-define=TODO_DRIVER=true` the app enables the
flutter_driver extension. Every widget a scenario uses is wrapped in
`TodoId`: a `ValueKey` and a `Semantics.identifier` (`TodoIds`).
`requestData('state')` answers the variant, the lists with their counts and
their tasks, `held` while a write is held, and `openError` when the store
could not be opened.

Used by the exp1 apps of `tekartik/idb_shim_more.dart` (sdb),
`tekartik/sembast_flutter_more.dart` (sembast) and
`tekartik/fs_shim_test.dart` (fs_shim).
