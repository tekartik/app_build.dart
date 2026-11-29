import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_deploy/fs_deploy.dart';

/// The folder of the Flutter web engine (CanvasKit, skwasm) in a web build.
const flutterWebEngineFolder = 'canvaskit';

/// Whether the web build in [buildFolder] loads its engine from its own
/// site: `"useLocalCanvasKit":true` in the build config of its
/// `flutter_bootstrap.js`, what `flutter build web --no-web-resources-cdn`
/// writes (the default of `FlutterWebAppBuildOptions.webResourcesCdn`). Its
/// [flutterWebEngineFolder] must then be deployed with it.
///
/// False when there is no `flutter_bootstrap.js` (not a Flutter build).
bool flutterWebBuildUsesLocalEngine(String buildFolder) {
  final bootstrap = File(join(buildFolder, 'flutter_bootstrap.js'));
  if (!bootstrap.existsSync()) {
    return false;
  }
  return bootstrap.readAsStringSync().contains('"useLocalCanvasKit":true');
}

/// Copies the engine folder ([flutterWebEngineFolder]) of the web build in
/// [buildFolder] to [deployDir] when the build loads its engine from its own
/// site ([flutterWebBuildUsesLocalEngine]) and the copy of the build left it
/// out: a `deploy.yaml` listing the files to deploy, written when the engine
/// came from Google's CDN, deploys an app that stays on its splash screen
/// (the hosting rewrite answers its `canvaskit/` requests with
/// `index.html`).
///
/// Call it right after the copy of the build to [deployDir] (`fsDeploy`
/// empties [deployDir] first): an engine folder already there came from the
/// copy rules, whole or part, and is kept as it is.
///
/// Returns whether it copied the engine.
Future<bool> flutterWebDeployLocalEngine({
  required String buildFolder,
  required String deployDir,
}) async {
  final engine = Directory(join(buildFolder, flutterWebEngineFolder));
  final deployedEngine = Directory(join(deployDir, flutterWebEngineFolder));
  if (deployedEngine.existsSync() ||
      !engine.existsSync() ||
      !flutterWebBuildUsesLocalEngine(buildFolder)) {
    return false;
  }
  await fsDeploy(
    options: FsDeployOptions()..noSymLink = true,
    src: engine,
    dst: deployedEngine,
  );
  return true;
}
