import 'dart:io';

import 'package:path/path.dart';

/// The folder of the package of the running script: the nearest folder
/// above `Platform.script` holding a `pubspec.yaml` (a tool run as
/// `dart run tool/<tool>.dart`, or `tool/site/<tool>.dart`, from any
/// folder), else the current folder.
String scriptPackagePath() {
  var script = Platform.script;
  if (script.isScheme('file')) {
    var dir = dirname(script.toFilePath());
    while (true) {
      if (File(join(dir, 'pubspec.yaml')).existsSync()) {
        return dir;
      }
      var parent = dirname(dir);
      if (parent == dir) {
        break;
      }
      dir = parent;
    }
  }
  return absolute('.');
}
