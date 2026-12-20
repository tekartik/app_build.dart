import 'dart:io';

import 'package:cv/cv.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_common_utils/common_utils_import.dart';
import 'package:tekartik_deploy/fs_deploy.dart';
import 'package:tekartik_flutter_build/app_build.dart'
    show flutterWebDeployLocalEngine;
import 'package:tekartik_web_publish/web_publish.dart';

/// The environment to run the `firebase` CLI in: [environment] (the
/// current shell environment by default, left unchanged) with the folder
/// of the `firebase` executable first in its paths, so that its
/// `#!/usr/bin/env node` finds the node installed beside it. On a Mac the
/// nvm default node (18) can come first in the PATH, and firebase-tools 15
/// refuses it ("incompatible with Node.js v18"); Homebrew's node is next to
/// `firebase`. The same paths when `firebase` is not found.
ShellEnvironment firebaseCliEnvironment({ShellEnvironment? environment}) {
  var cli = ShellEnvironment(environment: environment ?? shellEnvironment);
  var firebase = whichSync(
    'firebase',
    environment: cli,
    includeParentEnvironment: false,
  );
  if (firebase != null) {
    var folder = dirname(firebase);
    cli.paths
      ..remove(folder)
      ..prepend(folder);
  }
  return cli;
}

/// Default `public` folder of a hosting target, relative to the hosting
/// directory (the one holding `firebase.json`).
const firebaseDefaultPublicDir = 'public';

/// Default directory the built web app is copied into before Firebase
/// deploy/serve: `<hosting dir>/public`.
var firebaseDefaultWebDeployDir = join(
  firebaseDefaultHostingDir,
  firebaseDefaultPublicDir,
);

/// Default deploy directory, i.e. [firebaseDefaultWebDeployDir].
var firebaseDefaultDeployDir = firebaseDefaultWebDeployDir;

/// Default Firebase hosting config directory relative to the project root:
/// `deploy/firebase/hosting`.
var firebaseDefaultHostingDir = join('deploy', 'firebase', 'hosting');

/// Identifies the Firebase project/hosting target to deploy or serve to.
class FirebaseDeployOptions implements WebAppDeployOptions {
  /// Firebase project ID (used with `firebase --project`).
  String projectId;

  /// Firebase Hosting site ID to bind [target] to (used with
  /// `firebase target:apply hosting`).
  String hostingId;

  /// Hosting target name (used with `deploy --only hosting:<target>`).
  String target;

  /// Creates deploy options for [projectId], binding hosting [target] to
  /// [hostingId].
  FirebaseDeployOptions({
    required this.projectId,
    required this.hostingId,
    required this.target,
  });

  /// Returns a copy of these options, overriding [projectId], [hostingId]
  /// and/or [target] while keeping the rest unchanged.
  FirebaseDeployOptions copyWith({
    String? projectId,
    String? hostingId,
    String? target,
  }) {
    return FirebaseDeployOptions(
      projectId: projectId ?? this.projectId,
      hostingId: hostingId ?? this.hostingId,
      target: target ?? this.target,
    );
  }
}

String _fixFolder(String path, String folder) {
  if (isAbsolute(folder)) {
    return folder;
  }
  return join(path, folder);
}

/// A deploy or serve action on the web app at `path`, i.e.
/// [firebaseWebAppDeploy] or [firebaseWebAppServe].
typedef FirebaseWebAppAction =
    Future<void> Function(
      String path,
      FirebaseDeployOptions options, {
      String? deployDir,
      FirebaseWebAppActionController? controller,
    });

/// Configures the hosting target/hosting-id binding if needed then runs the
/// `firebase` command built by [command] from the deploy directory.
Future<void> _firebaseWebAppRunHostingCommand(
  String path,
  FirebaseDeployOptions options, {
  String? deployDir,
  FirebaseWebAppActionController? controller,
  required String Function(String projectId, String target) command,
}) async {
  deployDir = _fixFolder(path, deployDir ?? firebaseDefaultHostingDir);

  var projectId = options.projectId;
  var target = options.target;

  var shell = Shell(environment: firebaseCliEnvironment()).pushd(deployDir);
  controller?.shell = shell;

  await _firebaseWebAppPrepareHosting(path, options, deployDir: deployDir);

  await shell.run(command(projectId, target));
}

/// Deploys the already-built web app under [deployDir] (defaults to
/// [firebaseDefaultHostingDir] resolved against [path]; relative paths are
/// resolved against [path]) to Firebase Hosting, using [options] for the
/// project/target/hosting-id.
///
/// Configures the hosting target/hosting-id binding first if needed. If
/// [controller] is given, it's wired to the underlying shell so
/// [FirebaseWebAppActionController.cancel] can abort the deploy.
Future<void> firebaseWebAppDeploy(
  String path,
  FirebaseDeployOptions options, {
  String? deployDir,
  FirebaseWebAppActionController? controller,
}) async {
  await _firebaseWebAppRunHostingCommand(
    path,
    options,
    deployDir: deployDir,
    controller: controller,
    command: (projectId, target) =>
        'firebase --project $projectId deploy --only hosting:$target',
  );
}

/// Configure hosting for target if needed
Future _firebaseWebAppPrepareHosting(
  String path,
  FirebaseDeployOptions options, {
  String? deployDir,
}) async {
  deployDir = _fixFolder(path, deployDir ?? firebaseDefaultHostingDir);

  var projectId = options.projectId;
  var target = options.target;
  var hostingId = options.hostingId;

  try {
    var firebaseRcMap = parseJsonObject(
      File(join(deployDir, '.firebaserc')).readAsStringSync(),
    )!;
    var existingHostingId = firebaseRcMap.getKeyPathValue([
      'targets',
      projectId,
      'hosting',
      target,
      0,
    ]);
    if (existingHostingId == hostingId) {
      // Hosting id matches
      return;
    }
  } catch (_) {}

  // Configure hosting for target
  var shell = Shell(environment: firebaseCliEnvironment()).pushd(deployDir);
  await shell.run('firebase --project $projectId target:clear hosting $target');
  await shell.run(
    'firebase --project $projectId target:apply hosting $target $hostingId',
  );
}

/// Copies the built web app from `[path]/build/[folder]` into
/// `<deployDir>/<publicDir>` (where [deployDir] defaults to
/// [firebaseDefaultHostingDir] resolved against [path], and [publicDir] to
/// [firebaseDefaultPublicDir]), following the
/// copy rules declared in that build folder's `deploy.yaml` when present,
/// copying the whole build folder otherwise. The Flutter engine
/// (`canvaskit/`) is copied too when the build serves it and `deploy.yaml`
/// left it out (`flutterWebDeployLocalEngine`).
///
/// [folder] is the build output subfolder under `build/`, defaulting to
/// `'web'`.
///
/// Throws a [StateError] if the build folder is missing.
Future<void> firebaseWebAppBuildToDeploy(
  String path, {
  String? deployDir,
  String? publicDir,
  String folder = 'web',
}) async {
  var buildFolder = join(path, 'build', folder);
  deployDir = join(
    _fixFolder(path, deployDir ?? firebaseDefaultHostingDir),
    publicDir ?? firebaseDefaultPublicDir,
  );

  var buildDir = Directory(buildFolder);
  // ignore: avoid_slow_async_io
  if (!await buildDir.exists()) {
    throw StateError('Missing build folder ($buildFolder), build first');
  }

  var deployFile = File(join(buildFolder, 'deploy.yaml'));
  // ignore: avoid_slow_async_io
  var hasDeployFile = await deployFile.exists();

  await fsDeploy(
    options: FsDeployOptions()..noSymLink = true,
    // When null, the whole folder is copied.
    yaml: hasDeployFile ? deployFile : null,
    src: buildDir,
    dst: Directory(deployDir),
  );
  await flutterWebDeployLocalEngine(
    buildFolder: buildFolder,
    deployDir: deployDir,
  );
}

/// Typo error - Use firebaseWebAppBuildToDeploy
@Deprecated('Typo error - Use firebaseWebAppBuildToDeploy')
var firebaseWepAppBuildToDeploy = firebaseWebAppBuildToDeploy;

/// Serves the already-built web app under [deployDir] (defaults to
/// [firebaseDefaultHostingDir] resolved against [path]) locally via
/// `firebase emulators:start`, using [options] for the project/target.
///
/// Configures the hosting target/hosting-id binding first if needed. If
/// [controller] is given, it's wired to the underlying shell so
/// [FirebaseWebAppActionController.cancel] can stop the emulator.
Future<void> firebaseWebAppServe(
  String path,
  FirebaseDeployOptions options, {
  String? deployDir,
  FirebaseWebAppActionController? controller,
}) async {
  await _firebaseWebAppRunHostingCommand(
    path,
    options,
    deployDir: deployDir,
    controller: controller,
    command: (projectId, target) =>
        'firebase emulators:start --project $projectId --only hosting:$target',
  );
}

/// Lets callers cancel an in-progress [firebaseWebAppDeploy] or
/// [firebaseWebAppServe] action.
class FirebaseWebAppActionController {
  Shell? _shell;

  /// Kills the underlying `firebase` shell command, aborting the deploy or
  /// serve action it was passed to.
  void cancel() {
    _shell?.kill();
  }
}

/// Firebase web app action controller private extension
extension FirebaseWebAppActionControllerPrvExt
    on FirebaseWebAppActionController {
  set shell(Shell shell) {
    _shell = shell;
  }

  /// The shell [cancel] kills, `null` until one is set.
  Shell? get shell => _shell;
}
