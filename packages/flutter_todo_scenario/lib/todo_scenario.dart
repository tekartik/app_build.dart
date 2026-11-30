/// The scenario tool of the todo scenario app
/// (`tekartik_flutter_todo_scenario_app`): the same scenarios on every
/// variant of an app, a variant being one way to store its data.
///
/// ```dart
/// Future<void> main(List<String> arguments) => todoScenarioTool(
///   variants: [
///     TodoVariant('io', {'linux', 'android'}, dir: appDir),
///     TodoVariant('web', {'web'}, dir: appDir, webPort: 8771,
///         target: 'lib/main_web.dart'),
///   ],
/// ).main(arguments);
/// ```
///
/// io only (the host).
library;

export 'package:tekartik_flutter_driver_build/flutter_driver_build.dart'
    show ChromeDisplay, FlutterScenarioOptions, FlutterScenarioTool;

export 'src/todo_driver.dart' show TodoDriver, TodoState, TodoStateList;
export 'src/todo_find_dir.dart' show todoFindDir;
export 'src/todo_scenarios.dart'
    show
        TodoCrudScenario,
        TodoHeldWrite,
        TodoHotReloadScenario,
        TodoHotRestartScenario,
        TodoRestartScenario,
        TodoScenario,
        TodoSession,
        TodoTwoTabsScenario,
        TodoVariant,
        TodoWebTabExt,
        todoScenarioTool,
        todoScenarios;
