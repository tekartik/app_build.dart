// Builds the demo app for the desktop of this machine and packages it for
// download, in build/desktop_release/: on Windows the app in a folder (the
// Visual C++ runtime next to it), its .zip and its Inno Setup 7 installer;
// on Linux a .tar.gz (with its install.sh) and a .deb; on macOS a .zip of
// the .app and a .dmg.
//
//     dart run tool/desktop_release.dart             # build, package
//     dart run tool/desktop_release.dart --no-build  # package the last build
//     dart run tool/desktop_release.dart --check     # and try them
//
// --check installs what was made, starts the app for a few seconds, and
// removes it: on Windows the installer, silently, for the user, in a temp
// folder (its uninstall entry and start menu entry checked, then its
// uninstaller run); on Linux the .deb (sudo apt-get, the app started under
// xvfb-run); on macOS the .zip unzipped in a temp folder (its app started)
// and the .dmg mounted (its app and its Applications link checked). Made
// for the CI workflow (.github/workflows/demo_desktop_build.yml), on a
// machine where this demo is never installed.
//
// The platform folders (windows/, linux/, macos/) are generated when
// missing (`flutter create`), as the example ignores them.
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_flutter_build/inno_setup.dart';
import 'package:tekartik_flutter_build/linux_package.dart';
import 'package:tekartik_flutter_build/macos_package.dart';
import 'package:tekartik_flutter_build/windows_package.dart';

/// The name of the packages and of the command (`.deb`: no `_`).
const demoPackageName = 'tekartik-build-demo';

/// The name shown (window, start menu, apps list).
const demoDisplayName = 'Tekartik Build Demo';

/// The executable built (the name of the project).
const demoExecutable = 'tekartik_app_build_demo_flutter_app';

/// The identity of the demo for Windows: never changes.
const demoWindowsAppId = '10DC84E1-F2FB-4BBF-AC2A-AAB5440180A9';

/// How long the app must run when checked, before it is stopped.
const _checkRunDuration = Duration(seconds: 10);

Future<void> main(List<String> arguments) async {
  var parser = ArgParser()
    ..addFlag('build', defaultsTo: true, help: 'Builds the release first')
    ..addFlag('check', help: 'Installs, starts and removes what was made')
    ..addFlag('help', abbr: 'h', negatable: false);
  var options = parser.parse(arguments);
  if (options.flag('help')) {
    print(parser.usage);
    return;
  }
  var appDir = dirname(dirname(Platform.script.toFilePath()));
  var version = _versionOf(join(appDir, 'pubspec.yaml'));
  var output = join(appDir, 'build', 'desktop_release');
  if (Platform.isWindows) {
    if (options.flag('build')) {
      await _build(appDir, 'windows');
    }
    var package = await flutterWindowsPackage(
      bundleDir: flutterWindowsReleaseBundleDir(appDir),
      outputDir: output,
      info: FlutterWindowsPackageInfo(
        name: demoPackageName,
        version: version,
        executable: demoExecutable,
      ),
    );
    var setup = InnoSetupInfo(
      appId: demoWindowsAppId,
      name: demoDisplayName,
      version: version,
      fileVersion: flutterWindowsFileVersion(version),
      publisher: 'Tekartik',
      publisherUrl: 'https://github.com/tekartik/app_build.dart',
      executable: '$demoExecutable.exe',
      sourceDir: package.folder,
      outputDir: output,
      outputBaseName:
          '$demoPackageName-$version-windows-${flutterWindowsArch()}-setup',
    );
    var installer = await innoSetupBuild(setup);
    _printFiles(version, output, [
      for (var file in [
        await FlutterWindowsPackageFile.of(installer),
        ...package.files,
      ])
        (path: file.path, size: file.size),
    ]);
    if (options.flag('check')) {
      await _checkWindows(installer, setup);
    }
  } else if (Platform.isLinux) {
    if (options.flag('build')) {
      await _build(appDir, 'linux');
    }
    var files = await flutterLinuxPackage(
      bundleDir: flutterLinuxReleaseBundleDir(appDir),
      outputDir: output,
      info: FlutterLinuxPackageInfo(
        name: demoPackageName,
        displayName: demoDisplayName,
        version: version,
        executable: demoExecutable,
        summary: 'The demo app of tekartik app_build.dart',
        maintainer: 'Tekartik',
        homepage: 'https://github.com/tekartik/app_build.dart',
      ),
    );
    _printFiles(version, output, [
      for (var file in files) (path: file.path, size: file.size),
    ]);
    if (options.flag('check')) {
      await _checkLinux(
        files.firstWhere((file) => file.path.endsWith('.deb')).path,
      );
    }
  } else if (Platform.isMacOS) {
    if (options.flag('build')) {
      await _build(appDir, 'macos');
    }
    var files = await flutterMacosPackage(
      appDir: flutterMacosReleaseAppDir(appDir, appName: demoExecutable),
      outputDir: output,
      info: FlutterMacosPackageInfo(
        name: demoPackageName,
        displayName: demoDisplayName,
        version: version,
        appName: demoExecutable,
      ),
    );
    _printFiles(version, output, [
      for (var file in files) (path: file.path, size: file.size),
    ]);
    if (options.flag('check')) {
      await _checkMacos(
        zip: files.firstWhere((file) => file.path.endsWith('.zip')).path,
        dmg: files.firstWhere((file) => file.path.endsWith('.dmg')).path,
      );
    }
  } else {
    throw UnsupportedError('Windows, Linux or macOS only');
  }
}

/// The version of the package of [pubspec] (`0.0.1+1`).
String _versionOf(String pubspec) {
  var match = RegExp(
    r'^version:\s*(\S+)',
    multiLine: true,
  ).firstMatch(File(pubspec).readAsStringSync());
  return match?.group(1) ?? (throw StateError('No version in $pubspec'));
}

/// Builds the release of [platform], its folder generated first when
/// missing.
Future<void> _build(String appDir, String platform) async {
  var shell = Shell(workingDirectory: appDir);
  var project = platform == 'macos'
      ? join(appDir, 'macos', 'Runner.xcodeproj', 'project.pbxproj')
      : join(appDir, platform, 'CMakeLists.txt');
  if (!File(project).existsSync()) {
    await shell.runExecutableArguments('flutter', [
      'create',
      '--platforms',
      platform,
      '--org',
      'com.tekartik',
      '.',
    ]);
  }
  await shell.runExecutableArguments('flutter', [
    'build',
    platform,
    '--release',
  ]);
}

void _printFiles(
  String version,
  String output,
  List<({String path, int size})> files,
) {
  print('$demoDisplayName $version, in $output:');
  for (var file in files) {
    print('  ${basename(file.path)} (${file.size} bytes)');
  }
}

/// Starts [executable] and checks that it still runs after
/// [_checkRunDuration], then stops it.
Future<void> _checkRuns(String executable) async {
  var shell = Shell(throwOnError: false, verbose: false);
  ProcessResult? ended;
  Object? error;
  var run = shell
      .runExecutableArguments(executable, [])
      .then<void>((result) => ended = result, onError: (Object e) => error = e);
  await Future<void>.delayed(_checkRunDuration);
  if (ended != null || error != null) {
    throw StateError(
      '$executable stopped by itself: '
      '${ended == null ? error : 'exit code ${ended!.exitCode}, ${ended!.stderr}'}',
    );
  }
  // Killed: the run ends with a ShellException, expected.
  shell.kill();
  await run.timeout(
    const Duration(seconds: 30),
    onTimeout: () => throw StateError('$executable not stopped'),
  );
  print('Ran ${_checkRunDuration.inSeconds} s: $executable');
}

/// Waits until [condition] holds, checking every second for [timeout].
Future<void> _waitFor(
  String what,
  FutureOr<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  var end = DateTime.now().add(timeout);
  while (!await condition()) {
    if (DateTime.now().isAfter(end)) {
      throw StateError('Timeout: $what');
    }
    await Future<void>.delayed(const Duration(seconds: 1));
  }
}

/// Installs [installer] silently for the user in a temp folder, checks
/// its files, its uninstall entry and its start menu entry, starts the
/// app, then uninstalls it (even when a check failed) and checks that
/// nothing is left.
Future<void> _checkWindows(String installer, InnoSetupInfo info) async {
  var dir = join(
    Directory.systemTemp.createTempSync('desktop_release_check').path,
    'app',
  );
  var executable = join(dir, info.executable);
  var uninstallKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\'
      '{${info.appId}}_is1';
  var shortcut = join(
    Platform.environment['APPDATA']!,
    'Microsoft',
    'Windows',
    'Start Menu',
    'Programs',
    '${info.name}.lnk',
  );
  Future<String?> displayVersion() async {
    var result = await Shell(throwOnError: false, verbose: false)
        .runExecutableArguments('reg', [
          'query',
          uninstallKey,
          '/v',
          'DisplayVersion',
        ]);
    return result.exitCode == 0 ? '${result.stdout}' : null;
  }

  var shell = Shell(verbose: false);
  await shell.runExecutableArguments(installer, [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/CURRENTUSER',
    '/DIR=$dir',
  ]);
  try {
    if (!File(executable).existsSync()) {
      throw StateError('Not installed: $executable');
    }
    if (!(await displayVersion() ?? '').contains(info.version)) {
      throw StateError('No uninstall entry of ${info.version}: $uninstallKey');
    }
    if (!File(shortcut).existsSync()) {
      throw StateError('No start menu entry: $shortcut');
    }
    print('Installed: $executable, its uninstall and start menu entries');
    await _checkRuns(executable);
  } finally {
    // The uninstaller runs a copy of itself and returns at once: waited
    // for.
    var uninstaller = join(dir, 'unins000.exe');
    if (File(uninstaller).existsSync()) {
      await shell.runExecutableArguments(uninstaller, [
        '/VERYSILENT',
        '/SUPPRESSMSGBOXES',
        '/NORESTART',
      ]);
    }
  }
  await _waitFor('files removed', () => !File(executable).existsSync());
  await _waitFor(
    'start menu entry removed',
    () => !File(shortcut).existsSync(),
  );
  await _waitFor(
    'uninstall entry removed',
    () async => await displayVersion() == null,
  );
  Directory(dirname(dir)).deleteSync(recursive: true);
  print('Uninstalled: nothing left');
}

/// Installs [deb] (sudo apt-get, its dependencies with it), checks its
/// command, starts the app under xvfb-run, then removes the package (even
/// when a check failed) and checks that nothing is left.
Future<void> _checkLinux(String deb) async {
  var shell = Shell(verbose: false);
  var command = '/usr/bin/$demoPackageName';
  await shell.runExecutableArguments('sudo', [
    'apt-get',
    'install',
    '-y',
    absolute(deb),
  ]);
  try {
    if (!File(command).existsSync()) {
      throw StateError('Not installed: $command');
    }
    print('Installed: $command');
    // `timeout` stops it: 124 when it still ran then.
    var result = await Shell(throwOnError: false, verbose: false)
        .runExecutableArguments('timeout', [
          '${_checkRunDuration.inSeconds}',
          'xvfb-run',
          '-a',
          command,
        ]);
    if (result.exitCode != 124) {
      throw StateError(
        '$command stopped by itself (exit code ${result.exitCode}): '
        '${result.stderr}',
      );
    }
    print('Ran ${_checkRunDuration.inSeconds} s: $command');
  } finally {
    await shell.runExecutableArguments('sudo', [
      'apt-get',
      'remove',
      '-y',
      demoPackageName,
    ]);
  }
  if (File(command).existsSync() ||
      Directory('/opt/$demoPackageName').existsSync()) {
    throw StateError('Left after the removal: $command');
  }
  print('Removed: nothing left');
}

/// Unzips [zip] in a temp folder and starts its app; mounts [dmg] and
/// checks its app and its link to /Applications; then removes all of it.
Future<void> _checkMacos({required String zip, required String dmg}) async {
  var dir = Directory.systemTemp.createTempSync('desktop_release_check').path;
  var shell = Shell(verbose: false);
  String executableIn(String folder) =>
      join(folder, '$demoExecutable.app', 'Contents', 'MacOS', demoExecutable);
  try {
    var unzipped = join(dir, 'unzipped');
    await shell.runExecutableArguments('ditto', ['-x', '-k', zip, unzipped]);
    var executable = executableIn(unzipped);
    if (!File(executable).existsSync()) {
      throw StateError('Not in the .zip: $executable');
    }
    print('Unzipped: $executable');
    await _checkRuns(executable);
    var mount = join(dir, 'mount');
    await shell.runExecutableArguments('hdiutil', [
      'attach',
      '-nobrowse',
      '-readonly',
      '-mountpoint',
      mount,
      dmg,
    ]);
    try {
      if (!File(executableIn(mount)).existsSync()) {
        throw StateError('Not in the .dmg: ${executableIn(mount)}');
      }
      var applications = Link(join(mount, 'Applications'));
      if (!applications.existsSync() ||
          applications.targetSync() != '/Applications') {
        throw StateError('No link to /Applications in the .dmg');
      }
      print('Mounted: the app and its link to /Applications');
    } finally {
      await shell.runExecutableArguments('hdiutil', ['detach', mount]);
    }
  } finally {
    Directory(dir).deleteSync(recursive: true);
  }
  print('Removed: nothing left');
}
