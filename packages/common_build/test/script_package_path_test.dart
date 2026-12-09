@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_common_build/script_package_path.dart';
import 'package:test/test.dart';

void main() {
  test('scriptPackagePath', () {
    var path = scriptPackagePath();
    // The test runs from a compiled copy (or not); either way, a package.
    expect(File(join(path, 'pubspec.yaml')).existsSync(), isTrue);
  });
}
