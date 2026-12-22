import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart';
import 'package:yaml/yaml.dart';

/// A file a desktop release publishes: a package or an installer, with its
/// key, its size and its SHA-256.
class FlutterDesktopPublishFile {
  /// Its path.
  final String path;

  /// Its key ([flutterDesktopPublishKeyOf]): what it is (`setup.exe`, `zip`,
  /// `tar.gz`, `deb`, `dmg`...), whatever the version in its name.
  final String key;

  /// Its size (bytes).
  final int size;

  /// Its SHA-256 (hex).
  final String sha256;

  /// A file of [path].
  const FlutterDesktopPublishFile({
    required this.path,
    required this.key,
    required this.size,
    required this.sha256,
  });

  /// Its name.
  String get name => basename(path);

  /// Its JSON form: key, name, size, sha256.
  Map<String, Object?> toJson() => {
    'key': key,
    'name': name,
    'size': size,
    'sha256': sha256,
  };

  @override
  String toString() => '$name ($key, $size bytes, sha256 $sha256)';
}

/// The extensions of the packages a desktop release publishes, lower cased
/// (an installer `.exe` only when named `-setup.exe` or `_setup.exe`).
const flutterDesktopPublishExtensions = {
  'zip',
  'deb',
  'rpm',
  'dmg',
  'pkg',
  'msi',
  'appimage',
  'snap',
  'flatpak',
};

/// The key of the file named [fileName] (its last path segment), from the
/// end of its name: `setup.exe` for an installer (`...-setup.exe`,
/// `..._setup.exe`), `tar.gz` for a `.tar.gz` (any `.tar.<x>`), else its
/// extension lower cased when it is one of
/// [flutterDesktopPublishExtensions] (`zip`, `deb`, `dmg`...). Null for a
/// file that is not a package (an installer script, a `.json`, an `.exe`
/// that is not an installer).
String? flutterDesktopPublishKeyOf(String fileName) {
  var name = fileName.split(RegExp(r'[/\\]')).last.toLowerCase();
  if (name.endsWith('-setup.exe') || name.endsWith('_setup.exe')) {
    return 'setup.exe';
  }
  var tar = RegExp(r'.\.tar\.([a-z0-9]+)$').firstMatch(name);
  if (tar != null) {
    return 'tar.${tar.group(1)}';
  }
  var dot = name.lastIndexOf('.');
  if (dot <= 0) {
    return null;
  }
  var extension = name.substring(dot + 1);
  return flutterDesktopPublishExtensions.contains(extension) ? extension : null;
}

/// True when the file named [fileName] is one of [version] (`1.2.3+4`), or
/// has no version in its name; false when its name holds another one (`...-
/// 1.2.2+3-...`), a package made before in the same folder.
///
/// The version in a name is after a `-` or a `_`: [version], without its
/// build number (`1.2.3`), or as a Windows file version (`1.2.3.4`).
bool flutterDesktopPublishIsOfVersion(String fileName, String version) {
  var name = fileName.split(RegExp(r'[/\\]')).last;
  if (!name.contains(RegExp(r'[-_]v?\d+\.\d+\.\d+'))) {
    return true;
  }
  return {version, version.split('+').first, version.replaceAll('+', '.')}.any(
    (version) => name.contains(
      RegExp('[-_]v?${RegExp.escape(version)}(?=[-_]|\\.[a-zA-Z]|\$)'),
    ),
  );
}

/// The version of the app whose build made [dir]: the `version:` of the
/// `pubspec.yaml` of the nearest folder above it, null when there is none.
String? flutterDesktopPublishVersionOf(String dir) {
  var folder = normalize(absolute(dir));
  while (true) {
    var pubspec = File(join(folder, 'pubspec.yaml'));
    if (pubspec.existsSync()) {
      try {
        if (loadYaml(pubspec.readAsStringSync()) case {
          'version': Object version,
        }) {
          return version.toString();
        }
      } on YamlException catch (_) {}
      return null;
    }
    var parent = dirname(folder);
    if (parent == folder) {
      return null;
    }
    folder = parent;
  }
}

/// The files a desktop release publishes from [dir] (where the packages
/// were made, `build/desktop_release` for instance): its packages and
/// installers ([flutterDesktopPublishKeyOf]), by name; not its folders nor
/// the other files (an installer script). Empty when there is none.
///
/// With [version] (see [flutterDesktopPublishVersionOf]), without the ones of
/// another version ([flutterDesktopPublishIsOfVersion]): the folder keeps the
/// packages of the releases made before, under the same keys.
Future<List<FlutterDesktopPublishFile>> flutterDesktopPublishFiles(
  String dir, {
  String? version,
}) async {
  var files = <FlutterDesktopPublishFile>[];
  await for (var entity in Directory(dir).list()) {
    if (entity is! File) {
      continue;
    }
    var key = flutterDesktopPublishKeyOf(entity.path);
    if (key == null ||
        (version != null &&
            !flutterDesktopPublishIsOfVersion(entity.path, version))) {
      continue;
    }
    var bytes = await entity.readAsBytes();
    files.add(
      FlutterDesktopPublishFile(
        path: entity.path,
        key: key,
        size: bytes.length,
        sha256: crypto.sha256.convert(bytes).toString(),
      ),
    );
  }
  files.sort((a, b) => a.name.compareTo(b.name));
  return files;
}

/// [files] as a Markdown table (name, key, size, SHA-256) under [title], a
/// line saying so when there is none.
String flutterDesktopPublishMarkdown(
  List<FlutterDesktopPublishFile> files, {
  String title = 'Files to publish',
}) => [
  '### $title',
  '',
  if (files.isEmpty)
    'None.'
  else ...[
    '| File | Key | Size | SHA-256 |',
    '| --- | --- | ---: | --- |',
    for (var file in files)
      '| `${file.name}` | `${file.key}` | ${file.size} | `${file.sha256}` |',
  ],
  '',
].join('\n');
