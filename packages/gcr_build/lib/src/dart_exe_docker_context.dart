import 'dart:io';

import 'package:dev_build/shell.dart';
import 'package:path/path.dart';

/// Prepares the docker build context of a Dart server compiled on this
/// machine for Linux x64 (`dart compile exe --target-os=linux
/// --target-arch=x64`, as the Firebase CLI does for Dart functions), so the
/// image only copies files: no Dart SDK nor workspace in the docker build,
/// which can then run on Cloud Build (`GcrProjectExt.cloudBuild`) without a
/// local docker.
///
/// - [contextPath]: the context folder, emptied first.
/// - [packagePath]: the Dart package of the server (the current directory
///   by default); relative paths below are resolved from it.
/// - [entryPoint]: the server main file (`bin/server.dart`).
/// - [executable]: where the compiled server goes in the context
///   (`bin/server`).
/// - [dockerfile]: the Dockerfile copied at the context root
///   (`Dockerfile`).
/// - [files]: other files to copy, context path to source path (e.g. a
///   native library: `{'lib/libfoo.so': '.local/linux-x64/libfoo.so'}`).
///
/// Throws a [ShellException] when the compilation fails and a
/// [PathNotFoundException] when a file is missing. Returns the absolute
/// context path.
Future<String> gcrPrepareDartExeDockerContext({
  required String contextPath,
  String packagePath = '.',
  String entryPoint = 'bin/server.dart',
  String executable = 'bin/server',
  String dockerfile = 'Dockerfile',
  Map<String, String> files = const {},
}) async {
  String resolve(String path) => normalize(absolute(packagePath, path));
  final context = resolve(contextPath);
  final contextDirectory = Directory(context);
  if (contextDirectory.existsSync()) {
    contextDirectory.deleteSync(recursive: true);
  }
  final executablePath = join(context, executable);
  Directory(dirname(executablePath)).createSync(recursive: true);
  await Shell(workingDirectory: packagePath).run(
    'dart compile exe ${shellArgument(entryPoint)} '
    '--target-os=linux --target-arch=x64 '
    '-o ${shellArgument(executablePath)}',
  );
  final copies = {'Dockerfile': dockerfile, ...files};
  for (final MapEntry(key: target, value: source) in copies.entries) {
    final targetPath = join(context, target);
    Directory(dirname(targetPath)).createSync(recursive: true);
    File(resolve(source)).copySync(targetPath);
  }
  return context;
}
