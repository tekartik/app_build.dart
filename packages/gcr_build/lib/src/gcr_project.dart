import 'package:dev_build/shell.dart';
import 'package:path/path.dart';
import 'package:process_run/stdio.dart';
import 'package:tekartik_common_build/version_io.dart';
import 'package:tekartik_common_utils/common_utils_import.dart';
import 'package:tekartik_gcr_build/gcr.dart';
import 'package:tekartik_gcr_build/src/docker.dart';

var _debug = false; // devWarning(true);
void _log(Object? message) {
  if (_debug) {
    // ignore: avoid_print
    print(message);
  }
}

/// A Docker Compose project deployed to Google Cloud Run, described by
/// [options]. Operations live on [GcrProjectExt].
class GcrProject {
  /// Whether shell commands log their output.
  final bool verbose;

  /// Working directory containing the project's `docker-compose` file.
  final String path;

  /// Google Cloud project/service/image configuration.
  final GcrProjectOptions options;

  /// Creates a project rooted at [path] (defaults to the current
  /// directory), described by [options]. [verbose] defaults to `false`.
  GcrProject({this.path = '.', required this.options, bool? verbose})
    : verbose = verbose ?? false;
}

/// Build, run, and Google Cloud Run deploy operations available on a
/// [GcrProject].
extension GcrProjectExt on GcrProject {
  Shell get _shell =>
      Shell(workingDirectory: path, verbose: verbose, commandVerbose: true);

  /// Configures `docker` to authenticate against Artifact Registry for
  /// [GcrProjectOptions.region], via `gcloud auth configure-docker`. Needed
  /// once per region after `gcloud auth login`.
  Future<void> configureDockerAuth() async {
    await _shell.run('''
    gcloud auth configure-docker ${options.region}-docker.pkg.dev
    ''');
  }

  /// Tags the local [GcrProjectOptions.image] with its full Artifact
  /// Registry path, in preparation for [dockerPush].
  Future<void> dockerTagImage() async {
    await _shell.run('''
  docker tag ${options.image} \\
${options.region}-docker.pkg.dev/${options.projectId}/${options.name}/${options.image}
  ''');
  }

  /// Kills any running containers ([kill]), then rebuilds and runs the
  /// project via `docker compose up --build --pull never`.
  Future<void> buildAndRun() async {
    try {
      await kill();
    } catch (_) {}
    if (_debug) {
      _log('Before running');
    }
    try {
      await _shell.cloneWithOptions(_shell.options.clone(verbose: true)).run('''
    docker compose up --build --pull never
    ''');
      if (_debug) {
        _log('After running');
      }
    } finally {
      if (_debug) {
        _log('Finally running');
      }
    }
  }

  /// Builds the project's Docker image via `docker compose build`, without
  /// running it.
  Future<void> build() async {
    await _shell.run('''
    docker compose build
    ''');
  }

  /// Runs the full pipeline: generates the version file, builds and tags
  /// the image, configures Docker auth, creates the Artifact Registry
  /// repository if needed (in parallel with the build/tag steps), then
  /// pushes ([dockerPush]) and deploys ([deploy]) the image.
  ///
  /// The version file is the generated `lib/src/version.dart` of the dart
  /// package at [path] (the one built into the image), refreshed from its
  /// `pubspec.yaml` (`generateVersion` of `tekartik_common_build`: a
  /// missing or hand-written file is left alone); nothing is generated when
  /// [path] is not a dart package.
  Future<void> buildAndDeploy() async {
    var futures = [
      shellStdioLinesGrouper.runZoned(() async {
        // The version of the package built into the image, the one at
        // [path] (when it is a dart package).
        if (File(join(path, 'pubspec.yaml')).existsSync()) {
          await generateVersion(path: path);
        }

        await build();

        await dockerTagImage();
      }),
      shellStdioLinesGrouper.runZoned(() async {
        await configureDockerAuth();

        await createArtifactRepository();
      }),
    ];
    await Future.wait(futures);

    await dockerPush();

    await deploy();
  }

  /// Lists all Artifact Registry repositories in
  /// [GcrProjectOptions.projectId], via `gcloud artifacts repositories list`.
  Future<List<GcrArtifactRepository>> listArtifactRepositories() async {
    var result = await _shell.run('''
    gcloud artifacts repositories list --project=${options.projectId} --format json
    ''');
    var text = result.outText;
    var list = jsonDecode(text.trim()) as List;
    return list
        .map((item) => GcrArtifactRepository.fromJson(item as Map))
        .toList();
  }

  /// Creates the Artifact Registry repository named
  /// [GcrProjectOptions.name] (with [GcrProjectOptions.description] if
  /// set).
  ///
  /// If [force] is `false` (the default), first checks (via
  /// [listArtifactRepositories]) whether a repository with that name
  /// already exists and, if so, does nothing instead of creating it. If
  /// [force] is `true`, that check is skipped and creation is always
  /// attempted.
  Future<void> createArtifactRepository({bool? force}) async {
    force ??= false;
    if (!force) {
      var list = await listArtifactRepositories();
      if (list.map((e) => e.repository).contains(options.name)) {
        stdout.writeln('Artifact repository "${options.name}" already exists');
        return;
      }
    }
    await _shell.run('''
    gcloud artifacts repositories create ${options.name} --repository-format=docker \\
      --location=${options.region} \\
      ${options.description == null ? '' : '--description ${shellArgument(options.description!)}'} \\
      --project=${options.projectId}
    ''');
  }

  /// Kills the project's running containers via `docker compose kill`, if
  /// any are running (`docker compose ps -q`, both run in [path]).
  Future<void> kill() async {
    var processIds = await dockerComposeGetRunningProcessIds(
      workingDirectory: path,
    );
    if (processIds.isNotEmpty) {
      await _shell.run('''
    docker compose kill
    ''');
    }
  }

  String get _dockerImage => options.imagePath;

  /// Pushes the tagged image (see [dockerTagImage]) to Artifact Registry
  /// via `docker push`.
  Future<void> dockerPush() async {
    await _shell.run('''
  docker push ${shellArgument(_dockerImage)}
  ''');
  }

  /// Deploys the image to Cloud Run as [GcrProjectOptions.serviceName],
  /// allowing unauthenticated access, via `gcloud run deploy`.
  ///
  /// The image must already have been pushed (see [dockerPush]).
  Future<void> deploy() async {
    await _shell.cloneWithOptions(_shell.options.clone(verbose: true)).run('''
        gcloud run deploy ${options.serviceName} \\
        --region ${options.region} \\
        --project ${options.projectId} \\
        --image ${shellArgument(_dockerImage)} \\
        ${options.memory == null ? '' : '--memory ${options.memory}'} \\
        --allow-unauthenticated
        ''');
  }

  /// Builds the image of the docker context [contextPath] ([path] by
  /// default) on Cloud Build and pushes it as
  /// `<GcrProjectOptions.imagePath>:<tag>`, via `gcloud builds submit`: no
  /// local docker needed. The Artifact Registry repository must exist
  /// ([createArtifactRepository]).
  Future<void> cloudBuild({String? contextPath, String tag = 'latest'}) async {
    await _shell.run(
      'gcloud builds submit ${shellArgument(absolute(path, contextPath ?? '.'))} '
      '--tag ${shellArgument('${options.imagePath}:$tag')} '
      '--project ${options.projectId}',
    );
  }

  /// The digest (`sha256:...`) of the pushed image tagged [tag], via `gcloud
  /// artifacts docker images describe`.
  ///
  /// Throws a [StateError] when gcloud answers no digest.
  Future<String> imageDigest({String tag = 'latest'}) async {
    final digest = (await _shell.run(
      'gcloud artifacts docker images describe '
      '${shellArgument('${options.imagePath}:$tag')} '
      '--project ${options.projectId} --format value(image_summary.digest)',
    )).outText.trim();
    if (digest.isEmpty) {
      throw StateError('no digest for ${options.imagePath}:$tag');
    }
    return digest;
  }

  /// The default service yaml path of [replaceService]:
  /// `build/gcr/<serviceName>.yaml` in [path].
  String get serviceYamlPath =>
      join(absolute(path), 'build', 'gcr', '${options.serviceName}.yaml');

  /// Deploys [GcrProjectOptions.serviceName] as [spec] describes, via a
  /// service yaml written to [yamlPath] ([serviceYamlPath] by default) and
  /// `gcloud run services replace`: volumes, limits, scaling and
  /// environment in one file, with any gcloud version.
  ///
  /// The image is [GcrServiceSpec.image], or the last pushed
  /// `<imagePath>:latest` by digest ([imageDigest]) when null, so that each
  /// build makes a new revision. Unlike [deploy], the service is left
  /// private: no `allUsers` invoker is added (call it with `gcloud auth
  /// print-identity-token`, see [gcloudIdentityToken]).
  ///
  /// Returns the image deployed.
  Future<String> replaceService(GcrServiceSpec spec, {String? yamlPath}) async {
    final image = spec.image ?? '${options.imagePath}@${await imageDigest()}';
    yamlPath ??= serviceYamlPath;
    final file = File(yamlPath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(
        spec.toServiceJson(serviceName: options.serviceName, image: image),
      ),
    );
    await _shell.run(
      'gcloud run services replace ${shellArgument(file.absolute.path)} '
      '--project ${options.projectId} --region ${options.region}',
    );
    return image;
  }

  /// Creates the Artifact Registry repository when missing
  /// ([createArtifactRepository]), builds and pushes the image of
  /// [contextPath] on Cloud Build ([cloudBuild]), then deploys it by digest
  /// as [spec] describes ([replaceService]; [GcrServiceSpec.image] is not
  /// used).
  ///
  /// Returns the image deployed.
  Future<String> cloudBuildAndReplaceService(
    GcrServiceSpec spec, {
    String? contextPath,
  }) async {
    await createArtifactRepository();
    await cloudBuild(contextPath: contextPath);
    final image = '${options.imagePath}@${await imageDigest()}';
    return await replaceService(
      GcrServiceSpec(
        image: image,
        port: spec.port,
        cpu: spec.cpu,
        memory: spec.memory,
        minInstances: spec.minInstances,
        maxInstances: spec.maxInstances,
        concurrency: spec.concurrency,
        timeoutSeconds: spec.timeoutSeconds,
        startupCpuBoost: spec.startupCpuBoost,
        executionEnvironment: spec.executionEnvironment,
        environment: spec.environment,
        volumes: spec.volumes,
      ),
    );
  }

  /// Lets [member] (e.g. `serviceAccount:<email>`, the identity of a cloud
  /// function of another project) call the private service
  /// (`roles/run.invoker`), via `gcloud run services add-iam-policy-binding`.
  Future<void> addInvoker(String member) async {
    await _shell.run(
      'gcloud run services add-iam-policy-binding ${options.serviceName} '
      '--member ${shellArgument(member)} --role roles/run.invoker '
      '--project ${options.projectId} --region ${options.region}',
    );
  }

  /// The url of the deployed service
  /// (`https://<serviceName>-<hash>.<region>.run.app`), via `gcloud run
  /// services describe`.
  ///
  /// Throws a [StateError] when gcloud answers no url.
  Future<Uri> serviceUrl() async {
    final url = (await _shell.run(
      'gcloud run services describe ${options.serviceName} '
      '--project ${options.projectId} --region ${options.region} '
      '--format value(status.url)',
    )).outText.trim();
    if (url.isEmpty) {
      throw StateError('no url for ${options.serviceName}');
    }
    return Uri.parse(url);
  }
}

/// An identity token of the gcloud account (`gcloud auth
/// print-identity-token`), to call a private Cloud Run service with an
/// `Authorization: Bearer <token>` header. The token is never printed.
Future<String> gcloudIdentityToken() async {
  final token = (await Shell(
    verbose: false,
    commandVerbose: false,
  ).run('gcloud auth print-identity-token')).outText.trim();
  if (token.isEmpty) {
    throw StateError('gcloud returned no identity token');
  }
  return token;
}
