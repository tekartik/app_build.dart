@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:tekartik_common_build/src/common_version_io.dart';
import 'package:test/test.dart';

void main() {
  test('Generate Version', () async {
    // Never this package: its version.dart is a tracked file.
    var dir = await Directory.systemTemp.createTemp('common_build_generate_');
    try {
      await File(
        join(dir.path, 'pubspec.yaml'),
      ).writeAsString('name: my_pkg\nversion: 1.2.3\n');
      await generateVersion(path: dir.path, force: true);
      var content = await File(
        join(dir.path, 'lib', 'src', 'version.dart'),
      ).readAsString();
      expect(content, startsWith('/// Generated - do not edit'));
      expect(content, contains("const packageVersionText = '1.2.3';"));
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test('version.dart of this package is the one of its pubspec', () async {
    var version = RegExp(
      r'^version:\s*(\S+)',
      multiLine: true,
    ).firstMatch(await File('pubspec.yaml').readAsString())!.group(1);
    expect(
      await File(join('lib', 'src', 'version.dart')).readAsString(),
      contains("const packageVersionText = '$version';"),
      reason: 'version bumped without generateVersion()',
    );
  });
  test('check gnerate version in example', () async {
    expect(Version.parse('1.0.0').toString(), '1.0.0');
    expect(checkGeneratedVersionFileContent(''), isFalse);
    expect(
      checkGeneratedVersionFileContent(
        generateVersionFileContent(version: Version(1, 0, 0)),
      ),
      isTrue,
    );
  });
}
