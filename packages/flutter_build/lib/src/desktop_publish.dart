import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart';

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

/// The files a desktop release publishes from [dir] (where the packages
/// were made, `build/desktop_release` for instance): its packages and
/// installers ([flutterDesktopPublishKeyOf]), by name; not its folders nor
/// the other files (an installer script). Empty when there is none.
Future<List<FlutterDesktopPublishFile>> flutterDesktopPublishFiles(
  String dir,
) async {
  var files = <FlutterDesktopPublishFile>[];
  await for (var entity in Directory(dir).list()) {
    if (entity is! File) {
      continue;
    }
    var key = flutterDesktopPublishKeyOf(entity.path);
    if (key == null) {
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
