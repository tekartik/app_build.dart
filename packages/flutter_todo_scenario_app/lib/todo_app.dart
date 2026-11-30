/// A small todo app (lists and their tasks) written once on a [TodoStore],
/// to run the same app on every implementation of a storage library:
///
/// ```dart
/// Future<void> main() async {
///   todoEnsureInitialized();
///   await runTodoApp(
///     TodoAppSetup(
///       variant: 'my_variant',
///       implementation: 'my storage, this way',
///       store: MyTodoStore(),
///     ),
///   );
/// }
/// ```
///
/// Built with `--dart-define=TODO_DRIVER=true`, the app enables the
/// flutter_driver extension: the scenario tool of
/// `tekartik_flutter_todo_scenario` drives it through its widget ids
/// ([TodoIds]) and reads its data (`requestData('state')`).
library;

export 'src/app/todo_setup.dart'
    show TodoAppSetup, runTodoApp, todoDriverEnabled, todoEnsureInitialized;
export 'src/ui/todo_app.dart' show TodoApp, TodoListsPage, TodoTasksPage;
export 'src/ui/todo_id.dart' show TodoId;
export 'todo_store.dart';
