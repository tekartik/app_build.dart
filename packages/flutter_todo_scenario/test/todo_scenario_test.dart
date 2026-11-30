import 'package:tekartik_flutter_todo_scenario/todo_scenario.dart';
import 'package:test/test.dart';

void main() {
  var tool = todoScenarioTool(
    variants: [
      TodoVariant('io', {'linux', 'android'}, dir: 'app'),
      TodoVariant(
        'web',
        {'web'},
        dir: 'app',
        webPort: 8771,
        target: 'lib/main_web.dart',
        heldWrite: TodoHeldWrite.committed,
      ),
      TodoVariant(
        'merged',
        {'linux', 'web'},
        dir: 'app',
        heldWriteByPlatform: {'web': TodoHeldWrite.committed},
      ),
    ],
    defaultVariant: 'merged',
  );

  test('variants', () {
    expect(tool.selectVariants('all', 'web').map((v) => v.name), [
      'web',
      'merged',
    ]);
    expect(tool.variant('web').target, 'lib/main_web.dart');
    expect(tool.variant('io').heldWriteOn('linux'), TodoHeldWrite.rolledBack);
    expect(tool.variant('web').heldWriteOn('web'), TodoHeldWrite.committed);
    expect(
      tool.variant('merged').heldWriteOn('linux'),
      TodoHeldWrite.rolledBack,
    );
    expect(tool.variant('merged').heldWriteOn('web'), TodoHeldWrite.committed);
    expect(tool.parser.parse([]).option('variant'), 'merged');
  });

  test('scenarios', () {
    expect(todoScenarios.map((scenario) => scenario.name), [
      'crud',
      'hot-reload',
      'hot-restart',
      'restart',
      'two-tabs',
    ]);
    var twoTabs = tool.selectScenarios('two-tabs').single;
    expect(twoTabs.needsApp, isFalse);
    expect(twoTabs.supports('linux'), isFalse);
    expect(twoTabs.supports('web'), isTrue);
  });
}
