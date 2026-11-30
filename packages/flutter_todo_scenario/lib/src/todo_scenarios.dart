import 'package:tekartik_flutter_driver_build/flutter_driver_build.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';

import 'todo_driver.dart';

/// What became of a write that was held (never completed) when the app was
/// restarted or hot restarted.
enum TodoHeldWrite {
  /// Its task is gone: the transaction was rolled back, or never reached
  /// the storage.
  rolledBack,

  /// Its task is there: the transaction had ended on its own (IndexedDB
  /// commits a transaction once no request is pending).
  committed,

  /// Either: not checked, the scenario prints which.
  any,
}

/// A variant of the todo scenario app: one way to store its data.
class TodoVariant extends FlutterScenarioVariant {
  @override
  final String dir;

  @override
  final List<String> createArguments;

  /// True when a single tab of the web app can open the store (OPFS).
  final bool oneTabAtATime;

  /// What a held write becomes after a restart, see [heldWriteOn].
  final TodoHeldWrite heldWrite;

  /// [heldWrite] of the platforms where it differs (a variant that picks
  /// its implementation per platform).
  final Map<String, TodoHeldWrite> heldWriteByPlatform;

  /// The platforms where the store cannot be reset (deleted) after a hot
  /// restart, a known limit: the connection of the previous run is still
  /// open in the page and the delete waits for it (sembast_web).
  final Set<String> noResetAfterHotRestartOn;

  /// Variant [name] of the app in [dir] for [platforms].
  TodoVariant(
    super.name,
    super.platforms, {
    required this.dir,
    super.webPort,
    super.target,
    super.onRequestPlatforms,
    this.createArguments = const [],
    this.oneTabAtATime = false,
    this.heldWrite = TodoHeldWrite.rolledBack,
    this.heldWriteByPlatform = const {},
    this.noResetAfterHotRestartOn = const {},
  });

  /// What a held write becomes after a restart on [platform].
  TodoHeldWrite heldWriteOn(String platform) =>
      heldWriteByPlatform[platform] ?? heldWrite;
}

/// The todo scenario app of a variant on a device (`flutter run --machine`
/// and flutter_driver), restarted by the scenarios.
class TodoSession extends FlutterScenarioSession {
  TodoDriver? _driver;

  /// Session of [variant] on [device], not launched yet.
  TodoSession(
    TodoVariant super.variant,
    super.device,
    FlutterScenarioOptions options,
  ) : super(
        options: options,
        // The app enables its flutter_driver extension.
        dartDefines: const ['TODO_DRIVER=true'],
      );

  @override
  TodoVariant get variant => super.variant as TodoVariant;

  /// The driver of the running app.
  TodoDriver get driver => _driver ?? (throw StateError('not launched'));

  @override
  Future<void> onConnected() async {
    _driver = TodoDriver.of(flutterDriver);
    var state = await driver.waitReady();
    step('connected: ${state.implementation}, ${state.path}');
  }
}

/// A scenario of the todo scenario app.
typedef TodoScenario = FlutterScenario<TodoSession>;

/// The todo driver of a web tab.
extension TodoWebTabExt on FlutterWebTab {
  /// Drives the app of the tab.
  TodoDriver get todo => TodoDriver.of(driver);
}

/// Lists and tasks through the UI, counts read back from the store.
class TodoCrudScenario extends TodoScenario {
  @override
  String get name => 'crud';

  @override
  String get description =>
      'reset, add a list and tasks, toggle, delete (counts read from the '
      'store)';

  @override
  Future<void> run(TodoSession session) async {
    var driver = session.driver;
    var state = await driver.reset();
    var groceries = state.list('Groceries')!;
    session.check(
      groceries.taskCount == 3 && groceries.doneCount == 1,
      'demo data: $groceries',
    );
    const name = 'Scenario list';
    await driver.addList(name);
    await driver.openList(name);
    await driver.addTask(name, 'First');
    await driver.addTask(name, 'Second');
    await driver.toggleTask(name, 'First');
    var list = (await driver.state()).list(name)!;
    session.check(
      list.taskCount == 2 && list.doneCount == 1,
      'list counts: $list',
    );
    await driver.deleteCurrentList(name);
    state = await driver.state();
    session.check(
      state.list(name) == null && state.lists.length == todoDemoData.length,
      'list deleted with its tasks: ${state.lists}',
    );
  }
}

/// Checks after a restart or a hot restart while a write was held.
Future<void> _checkAfterHeldRestart(TodoSession session, String name) async {
  var driver = session.driver;
  var state = await driver.state();
  session.check(!state.held, 'no write held after the restart');
  session.check(state.list(name) != null, 'list $name still there');
  var committed = state.taskTitles.contains(todoHeldTaskTitle);
  switch (session.variant.heldWriteOn(session.device.platform)) {
    case TodoHeldWrite.rolledBack:
      session.check(!committed, 'held write rolled back');
    case TodoHeldWrite.committed:
      session.check(
        committed,
        'held write committed (its transaction had ended on its own)',
      );
    case TodoHeldWrite.any:
      session.step(
        'held write ${committed ? 'committed' : 'rolled back'} (not checked)',
      );
  }
  // The store must be writable.
  await driver.openList(name);
  await driver.addTask(name, 'Written after restart');
  await driver.back();
  await driver.waitFor(TodoIds.addList);
  session.check(true, 'store writable');
}

/// The app and its store after a hot reload.
class TodoHotReloadScenario extends TodoScenario {
  @override
  String get name => 'hot-reload';

  @override
  String get description =>
      'add a list, open it, hot reload: the page shown and the open store '
      'are kept, the store writable';

  @override
  Future<void> run(TodoSession session) async {
    const name = 'Before hot reload';
    var driver = session.driver;
    await driver.reset();
    await driver.addList(name);
    await driver.openList(name);
    await session.hotReload();
    // A hot restart would show the lists page again.
    await driver.waitFor(TodoIds.addTask);
    session.check(true, 'still on the tasks page of $name');
    // The task is written through the store opened before the reload.
    await driver.addTask(name, 'Written after hot reload');
    await driver.back();
    await driver.waitFor(TodoIds.addList);
    var list = (await driver.state()).list(name);
    session.check(
      list != null && list.taskCount == 1,
      'list kept, store writable: $list',
    );
  }
}

/// Data and held write after a hot restart.
class TodoHotRestartScenario extends TodoScenario {
  @override
  String get name => 'hot-restart';

  @override
  String get description =>
      'add a list, hold a write, hot restart: the list is kept, the held '
      'write rolled back or committed as the variant expects, the store '
      'writable, then reset';

  @override
  Future<void> run(TodoSession session) async {
    const name = 'Before hot restart';
    await session.driver.reset();
    await session.driver.addList(name);
    await session.driver.holdWrite();
    session.step('write held');
    await session.hotRestart();
    await _checkAfterHeldRestart(session, name);
    // The store of the previous run must not block a delete.
    if (session.variant.noResetAfterHotRestartOn.contains(
      session.device.platform,
    )) {
      session.step(
        'known limit: no reset after a hot restart here (the delete waits '
        'for the connection of the previous run, still open): the app is '
        'restarted',
      );
      await session.restart();
    } else {
      await session.driver.reset();
      session.check(true, 'store reset after the hot restart');
    }
  }
}

/// Data and held write after a restart of the app.
class TodoRestartScenario extends TodoScenario {
  @override
  String get name => 'restart';

  @override
  String get description =>
      'add a list, hold a write, stop and launch the app: the list is '
      'persisted, the held write rolled back or committed as the variant '
      'expects, the store writable';

  @override
  Future<void> run(TodoSession session) async {
    const name = 'Before restart';
    await session.driver.reset();
    await session.driver.addList(name);
    await session.driver.holdWrite();
    session.step('write held');
    await session.restart();
    await _checkAfterHeldRestart(session, name);
  }
}

/// Two tabs of one browser on the same store.
class TodoTwoTabsScenario extends TodoScenario {
  @override
  String get name => 'two-tabs';

  @override
  String get description =>
      'web: two windows of one Chrome on the same store, a change made in '
      'one is seen in the other (a store for one tab at a time: the second '
      'opens it once the first has left)';

  @override
  bool get needsApp => false;

  @override
  bool supports(String platform) => platform == 'web';

  @override
  Future<void> run(TodoSession session) async {
    var variant = session.variant;
    var tabs = await session.startWebTabs();
    try {
      var a = await tabs.openTab('A');
      var state = await a.todo.waitReady();
      session.step('tab A: ${state.implementation}, ${state.path}');
      if (variant.oneTabAtATime) {
        await _oneTabAtATime(session, tabs, a);
      } else {
        await _sharedStore(session, tabs, a);
      }
    } catch (_) {
      for (var path in await tabs.saveScreenshots(
        session.options.failuresDir,
        '${variant.name}_$name',
      )) {
        session.step('screenshot: $path');
      }
      rethrow;
    } finally {
      await tabs.close();
    }
  }

  /// Both tabs use the same store.
  Future<void> _sharedStore(
    TodoSession session,
    FlutterWebTabs tabs,
    FlutterWebTab a,
  ) async {
    const name = 'From tab A';
    const task = 'Task from tab B';
    var b = await tabs.openTab('B');
    var state = await b.todo.waitReady();
    session.check(
      state.lists.map((list) => list.name).join(',') ==
          todoDemoData.keys.join(','),
      'tab B opens the store of tab A: ${state.lists.join(', ')}',
    );

    session.step('tab A adds a list');
    var listId = await a.todo.addList(name);
    await b.todo.waitState(
      (state) => state.list(name) != null,
      reason: 'list added in tab A read in tab B',
    );
    // Without any action in tab B: it was told of the change.
    await b.todo.waitFor(TodoIds.list(listId));
    session.check(true, 'tab B shows the list added in tab A');

    session.step('tab B adds a task to it');
    await b.todo.openList(name);
    await b.todo.addTask(name, task);
    state = await a.todo.waitState(
      (state) => state.list(name)?.taskCount == 1,
      reason: 'task added in tab B read in tab A',
    );
    session.check(
      true,
      'tab A reads the task added in tab B: ${state.list(name)}',
    );

    session.step('tab A marks it done');
    await a.todo.openList(name);
    await a.todo.toggleTask(name, task);
    await a.todo.back();
    await a.todo.waitFor(TodoIds.addList);
    state = await b.todo.waitState(
      (state) => state.list(name)?.doneCount == 1,
      reason: 'task done in tab A read in tab B',
    );
    session.check(
      true,
      'tab B reads the task done in tab A: ${state.list(name)}',
    );

    session.step('tab B deletes the list');
    await b.todo.deleteCurrentList(name);
    await a.todo.waitState(
      (state) => state.list(name) == null,
      reason: 'list deleted in tab B gone in tab A',
    );
    session.check(true, 'tab A no longer has the list deleted in tab B');
  }

  /// The store is locked by the tab that opened it.
  Future<void> _oneTabAtATime(
    TodoSession session,
    FlutterWebTabs tabs,
    FlutterWebTab a,
  ) async {
    const name = 'From tab A';
    await a.todo.addList(name);

    session.step('tab B, while tab A has the store');
    var b = await tabs.openTab('B');
    var state = await b.todo.waitState(
      (state) => state.openError != null,
      reason: 'tab B fails to open the store',
    );
    var error = state.openError!;
    session.check(
      true,
      'tab B cannot open the store held by tab A: '
      '${error.length > 120 ? '${error.substring(0, 120)}...' : error}',
    );

    session.step('tab A leaves, tab B loads the app again');
    await a.leave();
    await b.load();
    state = await b.todo.waitReady();
    session.check(
      state.list(name) != null,
      'tab B opens the store once tab A has left, with its list',
    );
    await b.todo.addList('From tab B');
    session.check(true, 'store writable in tab B');
  }
}

/// The scenarios, in run order.
final todoScenarios = <TodoScenario>[
  TodoCrudScenario(),
  TodoHotReloadScenario(),
  TodoHotRestartScenario(),
  TodoRestartScenario(),
  TodoTwoTabsScenario(),
];

/// The scenario tool of the todo scenario app for [variants]: the command
/// line of `FlutterScenarioTool` (`-v`, `-d`, `-s`, `--list`, `--chrome`...).
///
/// [prepare] runs before the scenarios of a variant on a platform (binaries
/// to set up), [defaultVariant] is the one run when none is asked (the
/// first by default).
FlutterScenarioTool<TodoVariant, TodoSession> todoScenarioTool({
  required List<TodoVariant> variants,
  Future<void> Function(TodoVariant variant, String platform)? prepare,
  String? defaultVariant,
}) => FlutterScenarioTool<TodoVariant, TodoSession>(
  variants: variants,
  scenarios: todoScenarios,
  createSession: TodoSession.new,
  prepare: prepare,
  defaultVariant: defaultVariant,
);
