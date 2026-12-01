import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart';
import 'package:process_run/shell.dart';

/// What a macOS release of a Flutter desktop app is: the names of its
/// packages ([flutterMacosPackage]).
class FlutterMacosPackageInfo {
  /// The package name (lowercase, `a-z0-9-`): the `.zip` and the `.dmg`.
  final String name;

  /// The name shown: the volume of the `.dmg`.
  final String displayName;

  /// The version (`1.2.3+4`).
  final String version;

  /// The name of the app bundle, without `.app` (its `PRODUCT_NAME`, the
  /// name of the Flutter project by default): its executable too
  /// (`Contents/MacOS/<appName>`).
  final String appName;

  /// A release of [name] [version].
  const FlutterMacosPackageInfo({
    required this.name,
    required this.displayName,
    required this.version,
    required this.appName,
  });

  /// The name of the `.zip`: `<name>-<version>-macos.zip` (a universal app,
  /// arm64 and x86_64, as Flutter builds it).
  String get zipName => '$name-$version-macos.zip';

  /// The name of the `.dmg`: `<name>-<version>-macos.dmg`.
  String get dmgName => '$name-$version-macos.dmg';
}

/// A package made by [flutterMacosPackage]: its path, size and SHA-256.
class FlutterMacosPackageFile {
  /// Its path.
  final String path;

  /// Its size (bytes).
  final int size;

  /// Its SHA-256 (hex).
  final String sha256;

  /// A file of [path].
  const FlutterMacosPackageFile({
    required this.path,
    required this.size,
    required this.sha256,
  });

  /// The file at [path] as it is now: its size and SHA-256 read.
  static Future<FlutterMacosPackageFile> of(String path) async {
    var bytes = await File(path).readAsBytes();
    return FlutterMacosPackageFile(
      path: path,
      size: bytes.length,
      sha256: crypto.sha256.convert(bytes).toString(),
    );
  }

  /// Its name.
  String get name => basename(path);

  @override
  String toString() => '$name ($size bytes, sha256 $sha256)';
}

/// The app bundle of the release build of the Flutter project at
/// [projectDir] (`flutter build macos --release`): the `<appName>.app` of
/// `build/macos/Build/Products/Release`.
String flutterMacosReleaseAppDir(
  String projectDir, {
  required String appName,
}) => join(
  projectDir,
  'build',
  'macos',
  'Build',
  'Products',
  'Release',
  '$appName.app',
);

/// Packages the app bundle [appDir] (`flutterMacosReleaseAppDir`) for
/// download in [outputDir]:
///
/// - with [zip], `<name>-<version>-macos.zip`: the `.app` (`ditto`, which
///   keeps its links, permissions and signature), unzipped anywhere;
/// - with [dmg], `<name>-<version>-macos.dmg`: a compressed disk image of
///   the `.app` and a link to `/Applications` to drag it to (`hdiutil`).
///
/// macOS only (`ditto`, `hdiutil`). Nothing is signed nor notarized beyond
/// what the build did: Gatekeeper asks before the first run of what was
/// downloaded.
Future<List<FlutterMacosPackageFile>> flutterMacosPackage({
  required String appDir,
  required FlutterMacosPackageInfo info,
  required String outputDir,
  bool zip = true,
  bool dmg = true,
}) async {
  if (!Directory(appDir).existsSync()) {
    throw StateError('No app bundle $appDir: flutter build macos --release');
  }
  await Directory(outputDir).create(recursive: true);
  var shell = Shell(verbose: false);
  var files = <FlutterMacosPackageFile>[];
  if (zip) {
    var path = join(outputDir, info.zipName);
    await _deleteIfExists(path);
    await shell.runExecutableArguments('ditto', [
      '-c',
      '-k',
      '--sequesterRsrc',
      '--keepParent',
      appDir,
      path,
    ]);
    files.add(await FlutterMacosPackageFile.of(path));
  }
  if (dmg) {
    var path = join(outputDir, info.dmgName);
    await _deleteIfExists(path);
    var staging = await Directory.systemTemp.createTemp('macos_package');
    try {
      await shell.runExecutableArguments('ditto', [
        appDir,
        join(staging.path, basename(appDir)),
      ]);
      await Link(join(staging.path, 'Applications')).create('/Applications');
      await shell.runExecutableArguments('hdiutil', [
        'create',
        '-volname',
        info.displayName,
        '-srcfolder',
        staging.path,
        '-ov',
        '-format',
        'UDZO',
        path,
      ]);
    } finally {
      await staging.delete(recursive: true);
    }
    files.add(await FlutterMacosPackageFile.of(path));
  }
  return files;
}

Future<void> _deleteIfExists(String path) async {
  var file = File(path);
  if (file.existsSync()) {
    await file.delete();
  }
}
