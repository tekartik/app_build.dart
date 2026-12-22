import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart';
import 'package:tekartik_common_build/headless_chrome.dart'
    show ChromeDisplay, closeChromeOnSignal;
import 'package:tekartik_flutter_build/device_test.dart'
    show flutterCreatePlatformsIfMissing;
import 'package:tekartik_flutter_build/flutter_run_machine.dart';

import 'flutter_scenario.dart';

/// The command line of a scenario tool: runs [scenarios] on the app
/// [variants], on a device.
///
/// ```text
/// -v, --variant    a variant name or all (the ones supporting the device)
/// -d, --device     flutter device id (default: the host desktop)
/// -s, --scenario   scenario names, comma separated, or all
///     --chrome     headless, virtual or visible: the Chrome of the scenarios
///                  starting their own
///     --web-port   port of the web app instead of the one of the variant
///     --list       variants, scenarios and devices
///     --verbose    the flutter run and app output
/// ```
///
/// For each variant: its missing platform folder is created, [prepare]
/// runs, then each scenario runs on a session ([createSession]), the app
/// launched for the first scenario needing it and stopped for one that does
/// not. A failed scenario saves a screenshot and gets a fresh app.
class FlutterScenarioTool<
  V extends FlutterScenarioVariant,
  S extends FlutterScenarioSession
> {
  /// The variants of the app.
  final List<V> variants;

  /// The scenarios, in run order.
  final List<FlutterScenario<S>> scenarios;

  /// Creates the session of a variant on a device, not launched.
  final S Function(
    V variant,
    FlutterRunDevice device,
    FlutterScenarioOptions options,
  )
  createSession;

  /// Prepares the app of a variant for a platform before its scenarios,
  /// once its platform folder exists (binaries to set up...).
  final Future<void> Function(V variant, String platform)? prepare;

  /// The variant run when none is asked, the first one when null.
  final String? defaultVariant;

  /// A tool of [scenarios] for [variants].
  FlutterScenarioTool({
    required this.variants,
    required this.scenarios,
    required this.createSession,
    this.prepare,
    this.defaultVariant,
  });

  /// The command line options.
  ArgParser get parser => ArgParser()
    ..addOption(
      'variant',
      abbr: 'v',
      help:
          '${variants.join(', ')} or all (but the ones on request on the '
          'platform, see --list)',
      defaultsTo: defaultVariant ?? variants.first.name,
    )
    ..addOption(
      'device',
      abbr: 'd',
      help: 'flutter device id (default: host desktop)',
    )
    ..addOption(
      'scenario',
      abbr: 's',
      help:
          '${scenarios.map((scenario) => scenario.name).join(', ')} or all, '
          'comma separated',
      defaultsTo: 'all',
    )
    ..addOption(
      'chrome',
      help:
          'Chrome of the scenarios starting their own: headless, virtual '
          '(windows on a virtual display, Linux) or visible (windows on the '
          'desktop)',
      allowed: [for (var display in ChromeDisplay.values) display.name],
      defaultsTo: ChromeDisplay.headless.name,
    )
    ..addOption(
      'web-port',
      help:
          'Port of the web app, instead of the one of the variant (when it '
          'is in use)',
    )
    ..addFlag('list', help: 'List variants, scenarios and devices')
    ..addFlag('verbose', help: 'Show the flutter run and app output')
    ..addFlag('help', abbr: 'h', negatable: false);

  /// The variant named [name].
  V variant(String name) => variants.firstWhere(
    (variant) => variant.name == name,
    orElse: () => throw ArgumentError.value(
      name,
      'variant',
      'one of ${variants.join(', ')}',
    ),
  );

  /// The variants asked by [name] for [platform]: for `all`, every variant
  /// supporting it but the ones running there on request only
  /// ([FlutterScenarioVariant.onRequestPlatforms]), else the one named,
  /// which must support it.
  List<V> selectVariants(String name, String platform) {
    if (name == 'all') {
      return [
        for (var variant in variants)
          if (variant.platforms.contains(platform) &&
              !variant.onRequestPlatforms.contains(platform))
            variant,
      ];
    }
    var selected = variant(name);
    if (!selected.platforms.contains(platform)) {
      throw ArgumentError(
        '${selected.name} does not support $platform '
        '(${selected.platforms.join(', ')})',
      );
    }
    return [selected];
  }

  String _platformText(V variant, String platform) =>
      variant.onRequestPlatforms.contains(platform)
      ? '$platform (on request)'
      : platform;

  /// The scenarios asked by [names] (comma separated, or `all`), in the
  /// order asked.
  List<FlutterScenario<S>> selectScenarios(String names) {
    var list = names.split(',');
    if (list.contains('all')) {
      return scenarios;
    }
    return [
      for (var name in list)
        scenarios.firstWhere(
          (scenario) => scenario.name == name,
          orElse: () => throw ArgumentError.value(
            name,
            'scenario',
            'one of ${scenarios.map((scenario) => scenario.name).join(', ')}',
          ),
        ),
    ];
  }

  /// Runs the tool with [arguments] and exits: 0 when every scenario
  /// passed, 1 otherwise.
  Future<void> main(List<String> arguments) async {
    closeChromeOnSignal();
    exit(await run(arguments));
  }

  /// Runs the tool with [arguments], returns its exit code: 0 when every
  /// scenario passed, 1 otherwise.
  Future<int> run(List<String> arguments) async {
    var results = parser.parse(arguments);
    if (results.flag('help')) {
      stdout.writeln(parser.usage);
      return 0;
    }

    var devices = await flutterRunDevices();
    if (results.flag('list')) {
      stdout.writeln('Variants:');
      for (var variant in variants) {
        stdout.writeln(
          '  ${variant.name.padRight(12)} '
          '${basename(variant.dir).padRight(18)} '
          '${variant.platforms.map((platform) => _platformText(variant, platform)).join(', ')}',
        );
      }
      stdout.writeln('Scenarios:');
      for (var scenario in scenarios) {
        stdout.writeln(
          '  ${scenario.name.padRight(12)} ${scenario.description}',
        );
      }
      stdout.writeln('Devices:');
      for (var device in devices) {
        stdout.writeln('  $device ${device.name}');
      }
      return 0;
    }

    var deviceId = results.option('device') ?? flutterHostDeviceId;
    var device = devices.firstWhere(
      (device) => device.id == deviceId,
      orElse: () => throw ArgumentError.value(
        deviceId,
        'device',
        'not connected, one of ${devices.join(', ')}',
      ),
    );
    var selectedVariants = selectVariants(
      results.option('variant')!,
      device.platform,
    );
    var selectedScenarios = selectScenarios(results.option('scenario')!);
    var options = FlutterScenarioOptions(
      verbose: results.flag('verbose'),
      chromeDisplay: ChromeDisplay.values.byName(results.option('chrome')!),
      webPort: int.tryParse(results.option('web-port') ?? ''),
    );

    var report = <String>[];
    var failures = 0;
    for (var variant in selectedVariants) {
      var prefix = '${variant.name.padRight(12)} ${device.id.padRight(16)}';
      stdout.writeln('== ${variant.name} on $device');
      await flutterCreatePlatformsIfMissing(variant.dir, [
        device.platform,
      ], arguments: variant.createArguments);
      await prepare?.call(variant, device.platform);
      var session = createSession(variant, device, options);
      try {
        for (var scenario in selectedScenarios) {
          if (!scenario.supports(device.platform)) {
            var line =
                '$prefix ${scenario.name.padRight(12)}         SKIP not on '
                '${device.platform}';
            stdout.writeln('  -- $line');
            report.add(line);
            continue;
          }
          // A scenario starting its own browser runs without the app.
          if (!scenario.needsApp) {
            await session.stop();
          } else if (!session.launched) {
            await session.launch();
          }
          stdout.writeln('  -- ${scenario.name}: ${scenario.description}');
          var stopwatch = Stopwatch()..start();
          String result;
          try {
            await scenario.run(session);
            result = 'PASS';
          } catch (e) {
            failures++;
            result = 'FAIL $e';
            stdout.writeln('    $e');
            await session.screenshot(
              join(
                options.failuresDir,
                '${variant.name}_${device.id}_${scenario.name}.png',
              ),
            );
            // Fresh app for the next scenario.
            if (scenario.needsApp) {
              await session.restart();
            }
          }
          var seconds = (stopwatch.elapsed.inMilliseconds / 1000)
              .toStringAsFixed(1)
              .padLeft(6);
          var line =
              '$prefix ${scenario.name.padRight(12)} ${seconds}s $result';
          stdout.writeln('    $line');
          report.add(line);
        }
      } catch (e) {
        failures++;
        report.add('$prefix launch FAIL $e');
        stdout.writeln('  $e');
      } finally {
        await session.stop();
      }
    }
    stdout.writeln('\nReport:');
    for (var line in report) {
      stdout.writeln('  $line');
    }
    return failures == 0 ? 0 : 1;
  }
}
