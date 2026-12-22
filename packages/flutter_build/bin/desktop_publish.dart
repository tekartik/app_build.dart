import 'dart:io';

import 'package:tekartik_flutter_build/desktop_publish.dart';

/// `dart run tekartik_flutter_build:desktop_publish [folder]`: the files a
/// desktop release publishes from [folder] (`build/desktop_release` by
/// default), see [flutterDesktopPublishFiles].
///
/// Only the ones of the version of the app (its `pubspec.yaml`, above
/// [folder]): the folder keeps the packages of the releases made before.
///
/// It publishes nothing yet: it lists them (name, key, size, SHA-256), and
/// in the summary of a GitHub Actions run (`GITHUB_STEP_SUMMARY`) when
/// there is one. Exit code 1 when the folder holds none.
Future<void> main(List<String> arguments) async {
  var dir = arguments.firstOrNull ?? 'build/desktop_release';
  if (!Directory(dir).existsSync()) {
    stderr.writeln('No folder $dir');
    exitCode = 1;
    return;
  }
  var version = flutterDesktopPublishVersionOf(dir);
  var files = await flutterDesktopPublishFiles(dir, version: version);
  stdout.writeln(
    '${files.length} files to publish from $dir (not published)'
    '${version == null ? '' : ', version $version'}:',
  );
  for (var file in files) {
    stdout.writeln('  $file');
  }
  var summary = Platform.environment['GITHUB_STEP_SUMMARY'];
  if (summary != null && summary.isNotEmpty) {
    await File(summary).writeAsString(
      flutterDesktopPublishMarkdown(
        files,
        title: 'Files to publish (not published yet)',
      ),
      mode: FileMode.append,
    );
  }
  if (files.isEmpty) {
    exitCode = 1;
  }
}
