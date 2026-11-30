import 'dart:io';

import 'package:path/path.dart';

/// The folder holding [marker] (a relative path such as
/// `exp1_app/pubspec.yaml`), searched upwards from the current directory,
/// then from the folder of the running script: the folder of an experiment,
/// wherever its tool is run from.
String todoFindDir(String marker) {
  for (var start in [
    Directory.current.path,
    dirname(Platform.script.toFilePath()),
  ]) {
    var dir = normalize(absolute(start));
    while (true) {
      if (File(join(dir, marker)).existsSync()) {
        return dir;
      }
      var parent = dirname(dir);
      if (parent == dir) {
        break;
      }
      dir = parent;
    }
  }
  throw StateError('No folder holding $marker above the current directory');
}
