# tekartik_flutter_todo_scenario

The scenario tool of the todo scenario app
([tekartik_flutter_todo_scenario_app](../flutter_todo_scenario_app)): the
same scenarios on every variant of an app, a variant being one way to store
its data. On the tooling of
[tekartik_flutter_driver_build](../flutter_driver_build).

```yaml
dependencies:
  tekartik_flutter_todo_scenario:
    git:
      url: https://github.com/tekartik/app_build.dart
      path: packages/flutter_todo_scenario
```

## The tool of an experiment

```dart
import 'package:tekartik_flutter_todo_scenario/todo_scenario.dart';

final appDir = join(todoFindDir(join('exp1_app', 'pubspec.yaml')), 'exp1_app');

Future<void> main(List<String> arguments) => todoScenarioTool(
  variants: [
    TodoVariant('io', {'android', 'linux'}, dir: appDir,
        target: 'lib/main_io.dart'),
    TodoVariant('web', {'web'}, dir: appDir, target: 'lib/main_web.dart',
        webPort: 8771, heldWrite: TodoHeldWrite.committed),
  ],
).main(arguments);
```

```bash
dart run tool/scenario_run.dart --list
dart run tool/scenario_run.dart -v all -d linux
dart run tool/scenario_run.dart -v web -d chrome -s two-tabs --chrome visible
```

| Scenario | Steps | Checks |
|---|---|---|
| `crud` | reset, add a list, add two tasks, toggle one, delete the list | the counts read back, the tasks deleted with their list |
| `hot-reload` | reset, add a list, open it, hot reload, add a task | still on the tasks page (the Dart state is kept), store writable |
| `hot-restart` | reset, add a list, hold a write, hot restart, reset | list kept, held write as the variant expects, store writable, then reset (deleted and created again) |
| `restart` | reset, add a list, hold a write, stop and launch | list persisted, held write as the variant expects, store writable |
| `two-tabs` (web) | two windows of one Chrome: A adds a list, B adds a task to it, A marks it done, B deletes the list | each change is read in the other window, and shown there without any action |
| `two-tabs` (`oneTabAtATime`) | A opens the store, B opens the app, A leaves, B loads again | B is refused while A has the store, then opens it with the data of A |

A variant says what a held write becomes after a restart (`heldWrite`,
`heldWriteByPlatform` when it differs per platform):
`TodoHeldWrite.rolledBack` (the default: the task is gone),
`committed` (the transaction had ended on its own, as IndexedDB does once
nothing is pending) or `any` (not checked, the scenario prints which).
`noResetAfterHotRestartOn` names the platforms where a known limit keeps
the store from being deleted after a hot restart (the connection of the
previous run is still open in the page): the scenario says so and restarts
the app instead. `onRequestPlatforms` names the platforms where the variant
only runs when asked by its name (`-v all` leaves it out there): a
combination that works without being worth every run.

## The tests of a store

```dart
import 'package:tekartik_flutter_todo_scenario/todo_store_test.dart';

void main() {
  todoStoreTests(() => MyTodoStore(location));
}
```

`todoStoreTests` checks what the app expects from a store, without the
app: created once, lists sorted with their counts, tasks in the order
added, a list deleted with its tasks, data kept by a close and gone after a
delete. The function returns a store on the same location each time.
