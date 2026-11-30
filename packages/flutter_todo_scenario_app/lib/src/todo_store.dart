import 'todo_model.dart';

/// The demo data added to a store just created: the lists and the titles of
/// their tasks, the first task of each list done.
const todoDemoData = <String, List<String>>{
  'Groceries': ['Milk', 'Bread', 'Coffee'],
  'Work': ['Review pull request'],
};

/// Title of the task written by [TodoStore.holdWrite], whose write never
/// completes.
const todoHeldTaskTitle = 'Held write task';

/// Todo lists and their tasks on a storage implementation: what an
/// experiment implements, the app and the scenarios being written once on
/// it.
///
/// The app is its only user: no change notification is needed (the app
/// knows what it wrote), ids are positive integers never reused while the
/// store exists.
abstract class TodoStore {
  /// Where the data is, shown in the app: a path, a database name.
  String get path;

  /// True while open.
  bool get isOpen;

  /// Opens the store, creating it when missing. Returns true when it was
  /// just created, empty: the app then adds [todoDemoData].
  Future<bool> open();

  /// Closes the store. Nothing when closed.
  Future<void> close();

  /// Deletes the store and its data, closed first: the next [open] creates
  /// it again.
  Future<void> delete();

  /// The todo lists sorted by name, each with the counts of its tasks.
  Future<List<TodoList>> getLists();

  /// The todo list [id], null when it does not exist.
  Future<TodoList?> getList(int id);

  /// The tasks of the list [listId], in the order they were added.
  Future<List<Task>> getTasks(int listId);

  /// Adds a todo list, returns its id.
  Future<int> addList(String name);

  /// Deletes a todo list and its tasks.
  Future<void> deleteList(int id);

  /// Adds a task to a list, returns its id.
  Future<int> addTask(int listId, String title);

  /// Marks a task as done or to do.
  Future<void> setTaskDone(int id, bool done);

  /// Deletes a task.
  Future<void> deleteTask(int id);

  /// Starts a write that never completes: a task titled
  /// [todoHeldTaskTitle] is added to the list [listId] in a transaction (or
  /// whatever groups writes here) that is never ended. Completes once the
  /// task is written and the write pending.
  ///
  /// For the scenarios restarting the app meanwhile: afterwards the store
  /// must open and be writable, the task being gone (rolled back) or there
  /// (already committed), which depends on the implementation.
  Future<void> holdWrite(int listId);

  /// Emits when someone else changed the data (another tab of the web app),
  /// null when the store cannot tell: the tabs of the web app then tell each
  /// other themselves.
  Stream<void>? get externalChanges => null;

  /// Called when someone else changed the data (another tab said so): a
  /// store keeping a copy of its data in memory loads the changes, the app
  /// reads again afterwards. Nothing to do for a store that reads its
  /// storage each time.
  Future<void> reload();
}

/// Adds [todoDemoData] to [store], just created.
Future<void> todoStoreAddDemoData(TodoStore store) async {
  for (var entry in todoDemoData.entries) {
    var listId = await store.addList(entry.key);
    var first = true;
    for (var title in entry.value) {
      var taskId = await store.addTask(listId, title);
      if (first) {
        await store.setTaskDone(taskId, true);
        first = false;
      }
    }
  }
}
