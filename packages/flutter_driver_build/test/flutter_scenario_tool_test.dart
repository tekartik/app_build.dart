import 'package:tekartik_flutter_driver_build/flutter_driver_build.dart';
import 'package:test/test.dart';

class _Variant extends FlutterScenarioVariant {
  const _Variant(
    super.name,
    super.platforms, {
    super.webPort,
    super.onRequestPlatforms,
  });

  @override
  String get dir => 'apps/$name';
}

class _Scenario extends FlutterScenario<FlutterScenarioSession> {
  _Scenario(this.name, {this.web = false});

  @override
  final String name;
  final bool web;

  @override
  String get description => 'scenario $name';

  @override
  bool get needsApp => !web;

  @override
  bool supports(String platform) => !web || platform == 'web';

  @override
  Future<void> run(FlutterScenarioSession session) async {}
}

void main() {
  var tool = FlutterScenarioTool<_Variant, FlutterScenarioSession>(
    variants: const [
      _Variant('native', {'android', 'linux'}),
      _Variant('web', {'web'}, webPort: 8761),
      _Variant('merged', {'android', 'linux', 'web'}, webPort: 8764),
      _Variant(
        'sometimes',
        {'linux', 'web'},
        webPort: 8765,
        onRequestPlatforms: {'web'},
      ),
    ],
    scenarios: [
      _Scenario('crud'),
      _Scenario('restart'),
      _Scenario('tabs', web: true),
    ],
    createSession: (variant, device, options) =>
        FlutterScenarioSession(variant, device, options: options),
    defaultVariant: 'merged',
  );

  test('variants of a platform', () {
    expect(tool.selectVariants('all', 'web').map((v) => v.name), [
      'web',
      'merged',
    ]);
    expect(tool.selectVariants('all', 'linux').map((v) => v.name), [
      'native',
      'merged',
      'sometimes',
    ]);
    // On request on the web: not in all (above), run when named.
    expect(tool.selectVariants('sometimes', 'web').single.webPort, 8765);
    expect(tool.selectVariants('web', 'web').single.webPort, 8761);
    expect(tool.variant('native').dir, 'apps/native');
    // Not for this platform, unknown.
    expect(() => tool.selectVariants('web', 'linux'), throwsArgumentError);
    expect(() => tool.selectVariants('other', 'linux'), throwsArgumentError);
  });

  test('scenarios asked', () {
    expect(tool.selectScenarios('all').map((s) => s.name), [
      'crud',
      'restart',
      'tabs',
    ]);
    expect(tool.selectScenarios('tabs,crud').map((s) => s.name), [
      'tabs',
      'crud',
    ]);
    expect(() => tool.selectScenarios('crud,other'), throwsArgumentError);
    var tabs = tool.selectScenarios('tabs').single;
    expect(tabs.needsApp, isFalse);
    expect(tabs.supports('linux'), isFalse);
    expect(tabs.supports('web'), isTrue);
  });

  test('options', () {
    var results = tool.parser.parse(['-s', 'crud', '--chrome', 'visible']);
    expect(results.option('variant'), 'merged');
    expect(results.option('scenario'), 'crud');
    expect(results.option('chrome'), 'visible');
    expect(
      () => tool.parser.parse(['--chrome', 'other']),
      throwsFormatException,
    );
  });

  test('a failed check', () {
    var session = FlutterScenarioSession(
      tool.variant('web'),
      FlutterRunDevice(id: 'chrome', name: 'Chrome', platform: 'web'),
    );
    expect(session.launched, isFalse);
    expect(() => session.flutterDriver, throwsStateError);
    expect(
      () => session.check(false, 'list added'),
      throwsA(
        isA<FlutterScenarioFailure>().having(
          (e) => '$e',
          'text',
          'Check failed: list added',
        ),
      ),
    );
  });
}
