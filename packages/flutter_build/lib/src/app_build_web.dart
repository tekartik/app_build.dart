import 'package:dev_build/build_support.dart';
import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:process_run/stdio.dart';
import 'package:tekartik_build_flutter/build_flutter.dart'
    show buildPlatformWeb, flutterProjectEntryPoint;
import 'package:tekartik_common_build/common_app_builder.dart';
import 'package:tekartik_common_build/serve_dir.dart';
import 'package:tekartik_deploy/fs_deploy.dart';
import 'package:tekartik_flutter_build/src/build_secrets.dart';
import 'package:tekartik_flutter_build/src/controller.dart';
import 'package:tekartik_flutter_build/src/web_build_engine.dart';
import 'package:tekartik_flutter_build/src/web_build_size.dart';
import 'package:tekartik_web_publish/web_publish.dart';

String _fixFolder(String path, String folder) {
  if (isAbsolute(folder)) {
    return folder;
  }

  return join(path, folder);
}

/// Which web renderer `flutter build web` should use, for
/// [FlutterWebAppBuildOptions.renderer].
enum FlutterWebRenderer {
  /// The HTML renderer. No longer supported by the Flutter tool.
  @Deprecated('no longer supported')
  html,

  /// The CanvasKit renderer (the default).
  canvasKit,
}

/// Options controlling `flutter build web`, for
/// [FlutterWebAppOptions.buildOptions].
class FlutterWebAppBuildOptions {
  /// The main entry-point file of the application, passed as `--target`.
  ///
  /// If omitted (`null`), `lib/main_web.dart` when the project has one,
  /// `lib/main.dart` (the Flutter default) otherwise, see
  /// [FlutterWebAppBuilder.entryPoint].
  final String? target;

  /// Web renderer to build with, or `null` for the Flutter tool's default.
  final FlutterWebRenderer? renderer;

  /// Whether to compile to WebAssembly (passes `--wasm`). Defaults to
  /// `false` when `null`.
  final bool? wasm;

  /// Whether a [wasm] build keeps its symbol names (`--no-strip-wasm`):
  /// a runtime error in the browser console then names the function that
  /// failed (`$func1259` otherwise, an "Attempt to execute code removed by
  /// Dart AOT compiler" for instance), at the cost of a bigger download.
  /// Defaults to `false` when `null` (the Flutter default, the names
  /// stripped). Ignored without [wasm].
  final bool? noStripWasm;

  /// Whether the app loads CanvasKit, skwasm and the fallback fonts from
  /// Google's CDN (www.gstatic.com, fonts.gstatic.com) at runtime, the
  /// Flutter default. Defaults to `false` when `null`: the build embeds
  /// them (`--no-web-resources-cdn`, the `canvaskit/` folder of
  /// `build/web`, already there in every build, served by the app's own
  /// site), so that the app sends no request, and no visitor IP, to Google
  /// before the user's consent (GDPR).
  final bool? webResourcesCdn;

  /// Values the build must not contain (credentials held in server code),
  /// checked by [FlutterWebAppBuilder.buildOnly] after each build: it throws
  /// a [BuildSecretsFoundException] before anything is copied or deployed.
  /// `null` or empty: no check.
  final List<BuildSecret>? secrets;

  /// Creates build options with the given [renderer], [wasm] flag,
  /// [noStripWasm] flag, [webResourcesCdn] flag and [target] entry point,
  /// each defaulting to `null` (the defaults of this builder).
  FlutterWebAppBuildOptions({
    this.renderer,
    this.wasm,
    this.noStripWasm,
    this.webResourcesCdn,
    this.target,
    this.secrets,
  });

  /// Returns a copy of these options, overriding [renderer], [wasm],
  /// [noStripWasm], [webResourcesCdn], [target] and/or [secrets] while
  /// keeping the rest unchanged (`copyWith(wasm: true)` for the WebAssembly
  /// variant of the same entry point).
  FlutterWebAppBuildOptions copyWith({
    FlutterWebRenderer? renderer,
    bool? wasm,
    bool? noStripWasm,
    bool? webResourcesCdn,
    String? target,
    List<BuildSecret>? secrets,
  }) {
    return FlutterWebAppBuildOptions(
      renderer: renderer ?? this.renderer,
      wasm: wasm ?? this.wasm,
      noStripWasm: noStripWasm ?? this.noStripWasm,
      webResourcesCdn: webResourcesCdn ?? this.webResourcesCdn,
      target: target ?? this.target,
      secrets: secrets ?? this.secrets,
    );
  }
}

/// The default entry point of a web build of the flutter project at
/// [path]: `lib/main_web.dart` when present, null otherwise (`lib/main.dart`,
/// the Flutter default).
String? flutterWebAppEntryPoint(String path) =>
    flutterProjectEntryPoint(path, platform: buildPlatformWeb);

/// The `flutter build web` command of [FlutterWebAppBuilder.buildOnly]:
/// `--wasm` when [wasm] (with `--no-strip-wasm` when [noStripWasm]),
/// `--no-web-resources-cdn` unless [webResourcesCdn] (see
/// [FlutterWebAppBuildOptions.webResourcesCdn]), `--target` [target] when
/// set and `--no-pub` when [noPub].
String flutterWebBuildCommand({
  bool wasm = false,
  bool noStripWasm = false,
  bool webResourcesCdn = false,
  String? target,
  bool noPub = false,
}) {
  var sb = StringBuffer('flutter build web');
  if (wasm) {
    sb.write(' --wasm');
    if (noStripWasm) {
      sb.write(' --no-strip-wasm');
    }
  }
  if (!webResourcesCdn) {
    sb.write(' --no-web-resources-cdn');
  }
  if (target != null) {
    sb.write(' --target ${shellArgument(target)}');
  }
  if (noPub) {
    sb.write(' --no-pub');
  }
  return sb.toString();
}

/// The `flutter run -d chrome` command of [FlutterWebAppBuilder.run]: on
/// [webPort], `--wasm` when [wasm], `--target` [target] when set, `--no-pub`
/// when [noPub], then [args] (quoted as needed).
String flutterWebRunCommand({
  required int webPort,
  bool wasm = false,
  String? target,
  bool noPub = false,
  List<String> args = const <String>[],
}) {
  var sb = StringBuffer('flutter run -d chrome --web-port $webPort');
  if (wasm) {
    sb.write(' --wasm');
  }
  if (target != null) {
    sb.write(' --target ${shellArgument(target)}');
  }
  if (noPub) {
    sb.write(' --no-pub');
  }
  if (args.isNotEmpty) {
    sb.write(' ${shellArguments(args)}');
  }
  return sb.toString();
}

/// Options for building, serving and deploying a Flutter web app, used by
/// [FlutterWebAppBuilder].
class FlutterWebAppOptions {
  /// Absolute, normalized path to the Flutter project.
  late final String path;

  /// Directory the built web app is copied to before deploy/serve.
  late final String deployDir;

  /// Local port used by [FlutterWebAppBuilder.run] and
  /// [FlutterWebAppBuilder.serve].
  late final int webPort;

  /// Options controlling `flutter build web`, or `null` for defaults.
  final FlutterWebAppBuildOptions? buildOptions;

  /// Creates options for the Flutter project at [path] (defaults to the
  /// current directory). [deployDir] defaults to `webAppDeployDirDefault`
  /// and [webPort] to `webAppServeWebPortDefault` when omitted.
  FlutterWebAppOptions({
    String? path,
    String? deployDir,
    int? webPort,
    this.buildOptions,
  }) {
    this.path = normalize(absolute(path ?? '.'));
    this.deployDir = deployDir ?? webAppDeployDirDefault;
    this.webPort = webPort ?? webAppServeWebPortDefault;
  }

  /// Returns a copy of these options, overriding [path], [deployDir],
  /// [webPort] and/or [buildOptions] while keeping the rest unchanged.
  FlutterWebAppOptions copyWith({
    String? path,
    String? deployDir,
    int? webPort,
    FlutterWebAppBuildOptions? buildOptions,
  }) {
    return FlutterWebAppOptions(
      path: path ?? this.path,
      deployDir: deployDir ?? this.deployDir,
      webPort: webPort ?? this.webPort,
      buildOptions: buildOptions ?? this.buildOptions,
    );
  }
}

/// Builds, serves and deploys a Flutter web app: wraps `flutter build web`
/// / `flutter run` / a local static server, plus copy-to-deploy and
/// optional [WebAppDeployer] deployment.
class FlutterWebAppBuilder implements CommonAppBuilder {
  /// Informational build/deploy target name (e.g. `'dev'`, `'prod'`), not
  /// passed to Flutter itself; purely for the caller's own bookkeeping.
  final String? target;

  /// Options controlling build/serve/deploy behavior.
  final FlutterWebAppOptions options;

  /// Deployer used by [deploy], or `null` if this builder doesn't support
  /// deploying (calling [deploy] then throws).
  final WebAppDeployer? deployer;

  /// If set, shell commands are run through this controller (letting
  /// callers observe/cancel them) instead of a plain [Shell].
  BuildShellController? controller;

  /// Absolute path to the Flutter project, i.e. `options.path`.
  @override
  String get path => options.path;

  /// Creates a builder for [options] (defaults to a fresh
  /// [FlutterWebAppOptions] for the current directory), optionally with a
  /// [deployer], [controller] and informational [target] name.
  FlutterWebAppBuilder({
    FlutterWebAppOptions? options,
    this.deployer,
    this.controller,
    this.target,
  }) : options = options ?? FlutterWebAppOptions();

  /// Returns a copy of this builder, overriding [controller] while keeping
  /// [options], [target] and [deployer] unchanged.
  FlutterWebAppBuilder copyWith({BuildShellController? controller}) {
    return FlutterWebAppBuilder(
      controller: controller ?? this.controller,
      options: options,
      target: target,
      deployer: deployer,
    );
  }

  Shell get _shell => controller?.shell ?? Shell(workingDirectory: path);

  /// Whether `pub get` (or `flutter pub get`) has already been resolved
  /// for [path], i.e. whether a `.dart_tool/package_config.json` file can
  /// be found for it.
  ///
  /// Correctly handles Dart/Flutter workspaces: for a workspace member,
  /// the workspace root's `package_config.json` is looked up instead of
  /// [path]'s own (which workspace members don't have).
  ///
  /// Useful to decide whether `--no-pub` can be safely passed to commands
  /// like `flutter build` / `flutter run` to skip a redundant (and slow)
  /// `pub get`.
  Future<bool> hasPubGetRun() async {
    try {
      await pathGetPackageConfigMap(path);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Runs [buildOnly] then copies the output to the deploy directory (see
  /// [buildToDeploy]), `deploy.yaml` is not required.
  Future<void> build() async {
    await buildOnly();
    await _webAppBuildToDeploy();
  }

  /// The entry point of the build and of [run]: the `target` of the build
  /// options, `lib/main_web.dart` when present, null otherwise
  /// (`lib/main.dart`, the Flutter default).
  String? get entryPoint =>
      options.buildOptions?.target ?? flutterWebAppEntryPoint(path);

  /// Runs `flutter build web` (regenerating the version file first if
  /// needed), applying [FlutterWebAppOptions.buildOptions]' `wasm`,
  /// `noStripWasm` and `webResourcesCdn` settings (web resources embedded
  /// by default) on the [entryPoint], then logs the built JS (and
  /// wasm) size (see [reportJsSize]). Passes `--no-pub` when [hasPubGetRun]
  /// reports `pub get` already ran for [path] (or its workspace).
  ///
  /// Then checks that `build/web` contains none of the build options'
  /// `secrets` ([checkNoSecrets]).
  Future<void> buildOnly() async {
    await generateVersionIfNeeded();
    var buildOptions = options.buildOptions;
    var shell = _shell;
    // var renderOptions = '';
    var wasm = buildOptions?.wasm ?? false;
    /*if (!wasm) {
      // not compatible with wasm
      switch (buildOptions?.renderer) {
        case FlutterWebRenderer.html:
          renderOptions = ' --web-renderer html';
          break;
        case FlutterWebRenderer.canvasKit:
          renderOptions = ' --web-renderer canvaskit';
          break;
        default:
      }
    }*/
    await shell.run(
      flutterWebBuildCommand(
        wasm: wasm,
        noStripWasm: buildOptions?.noStripWasm ?? false,
        webResourcesCdn: buildOptions?.webResourcesCdn ?? false,
        target: entryPoint,
        noPub: await hasPubGetRun(),
      ),
    );

    await reportJsSize();
    await checkNoSecrets();
  }

  /// The `secrets` of the build options, empty if none.
  List<BuildSecret> get secrets => options.buildOptions?.secrets ?? const [];

  /// Throws a [BuildSecretsFoundException] when `build/web` contains one of
  /// the [secrets] (see [buildCheckNoSecrets]), does nothing without
  /// secrets.
  Future<void> checkNoSecrets() async {
    if (secrets.isEmpty) {
      return;
    }
    await buildCheckNoSecrets(join(path, 'build', 'web'), secrets);
  }

  var _infoShownOnce = false;
  void _showInfoOnce() {
    if (_infoShownOnce) return;
    _infoShownOnce = true;
    stdout.writeln('Dir: $path');
    var deployDir = _fixFolder(path, options.deployDir);
    stdout.writeln('Deploy: $deployDir');
  }

  /// Copies the already-built web app from `build/web` into the deploy
  /// directory, following the copy rules in that folder's `deploy.yaml`
  /// when present, copying the whole folder otherwise. Does not rebuild.
  Future<void> buildToDeploy() async {
    await _webAppBuildToDeploy();
  }

  /// Checks whether `build/web/deploy.yaml` exists, i.e. whether the
  /// project has been built at least once with a deploy configuration
  /// present.
  Future<bool> hasDeployYamlFile() async {
    var buildFolder = join(path, 'build', 'web');
    var deployFile = File(join(buildFolder, 'deploy.yaml'));
    return deployFile.existsSync();
  }

  /// Copy to deploy using deploy.yaml when present, the whole build folder
  /// is copied otherwise. The engine (`canvaskit/`) is copied too when the build
  /// serves it and `deploy.yaml` left it out (see
  /// [flutterWebDeployLocalEngine]).
  Future<void> _webAppBuildToDeploy() async {
    _showInfoOnce();
    var buildFolder = join(path, 'build', 'web');
    var deployDir = _fixFolder(path, options.deployDir);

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
    if (await flutterWebDeployLocalEngine(
      buildFolder: buildFolder,
      deployDir: deployDir,
    )) {
      stdout.writeln(
        '$flutterWebEngineFolder/ deployed too: the build serves its engine '
        '(--no-web-resources-cdn), deploy.yaml did not list it',
      );
    }
  }

  /// Reads the size of the last build (see [FlutterWebBuildSize.read]),
  /// [buildDuration] being how long it took when known.
  Future<FlutterWebBuildSize> readBuildSize({Duration? buildDuration}) =>
      FlutterWebBuildSize.read(path, buildDuration: buildDuration);

  /// Logs the size of the built javascript (`main.dart.js` and its deferred
  /// parts) and, for a `--wasm` build, of the WebAssembly, raw and gzipped,
  /// to stdout, see [FlutterWebBuildSize.toLines].
  Future<void> reportJsSize() async {
    var size = await readBuildSize();
    for (var line in size.toLines()) {
      stdout.writeln(line);
    }
  }

  /// Runs `flutter clean` in the project directory (see
  /// [flutterWebAppClean]).
  Future<void> clean() async {
    await flutterWebAppClean(options.path);
  }

  /// Runs the app in Chrome (`flutter run -d chrome`) on
  /// [FlutterWebAppOptions.webPort], with the
  /// [FlutterWebAppOptions.buildOptions] of the build: `--wasm` when `wasm`
  /// is set, `--target` the [entryPoint], plus `--no-pub` when
  /// [hasPubGetRun] reports `pub get` already ran for [path] (or its
  /// workspace). [args] are appended to the command (`--release`,
  /// `--dart-define=...`). Blocks until `flutter run` exits.
  ///
  /// When [interactive] (the default without a [controller]), stdin is
  /// forwarded to `flutter run` so that its keys work (`r` hot reload, `R`
  /// hot restart, `q` quit), through `sharedStdIn`, which is terminated once
  /// `flutter run` exits so that the tool can exit too: nothing reads stdin
  /// in the process after that, make it the last step of a script. With a
  /// [controller] (the menus, which own stdin) or `interactive: false`, the
  /// command runs without stdin and `controller.cancel()` stops it.
  Future<void> run({
    List<String> args = const <String>[],
    bool? interactive,
  }) async {
    var buildOptions = options.buildOptions;
    var command = flutterWebRunCommand(
      webPort: options.webPort,
      wasm: buildOptions?.wasm ?? false,
      target: entryPoint,
      noPub: await hasPubGetRun(),
      args: args,
    );
    var controller = this.controller;
    if (interactive ?? controller == null) {
      var shell = Shell(workingDirectory: path, stdin: sharedStdIn);
      controller?.shell = shell;
      try {
        await shell.run(command);
      } finally {
        // Release stdin, the tool would never exit otherwise.
        try {
          await sharedStdIn.terminate();
        } catch (_) {
          // Already terminated.
        }
      }
    } else {
      await _shell.run(command);
    }
  }

  /// Deploys the contents of the deploy directory using [deployer].
  ///
  /// Throws a [StateError] if this builder has no [deployer].
  Future<void> deploy() async {
    if (deployer == null) {
      throw StateError('Missing deployer');
    }
    var deployDir = _fixFolder(path, options.deployDir);
    await deployer!.deploy(path: deployDir);
  }

  /// Serves the deploy directory locally over HTTP on
  /// [FlutterWebAppOptions.webPort], using `dhttpd` (activating it first
  /// if needed) with cross-origin isolation headers set for WASM/threaded
  /// support. See `tekartik_common_build`'s `DirServeBuilder`.
  Future<void> serve() async {
    var deployDir = _fixFolder(path, options.deployDir);
    await DirServeBuilder(
      ServeDirOptions(path: deployDir, port: options.webPort, secure: true),
      shell: _shell,
    ).serve();
  }

  /// Runs [build] followed by [serve].
  Future<void> buildAndServe() async {
    await build();

    await serve();
  }

  /// Runs [build] followed by [deploy].
  Future<void> buildAndDeploy() async {
    await build();

    await deploy();
  }
}

/// Builds, unless [build] is false, then reads the build size of the flutter
/// apps at [paths], in order.
///
/// Each app is built with [FlutterWebAppBuilder.buildOnly] and
/// [buildOptions] (`FlutterWebAppBuildOptions(wasm: true)` for the wasm size
/// too). Without building, the last build of each app is read. Print or save
/// the result with [flutterWebBuildSizeMarkdownTable] or
/// [flutterWebBuildSizeWriteReport].
Future<List<FlutterWebBuildSize>> flutterWebAppsBuildSize(
  List<String> paths, {
  bool build = true,
  FlutterWebAppBuildOptions? buildOptions,
}) async {
  var sizes = <FlutterWebBuildSize>[];
  for (var path in paths) {
    var builder = FlutterWebAppBuilder(
      options: FlutterWebAppOptions(path: path, buildOptions: buildOptions),
    );
    Duration? buildDuration;
    if (build) {
      var stopwatch = Stopwatch()..start();
      await builder.buildOnly();
      buildDuration = stopwatch.elapsed;
    }
    sizes.add(await builder.readBuildSize(buildDuration: buildDuration));
  }
  return sizes;
}

/// Runs `flutter clean` in [directory].
Future<void> flutterWebAppClean(String directory) async {
  var shell = Shell().cd(directory);
  await shell.run('flutter clean');
}
