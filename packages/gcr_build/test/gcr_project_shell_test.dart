// The fakes are sh scripts.
@TestOn('vm && !windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';
import 'package:tekartik_gcr_build/gcr.dart';
import 'package:test/test.dart';

/// A fake `docker` and `gcloud`: each call is logged as `<cwd>|<args>` in
/// `$FAKE_LOG`, nothing real runs (nothing is built, pushed nor deployed).
///
/// `docker compose ps -q` answers a container id where a compose file is,
/// and fails elsewhere, as docker does.
const _fakeDocker = r'''#!/bin/sh
echo "$(pwd -P)|docker $*" >> "$FAKE_LOG"
if [ "$1" = "compose" ] && [ "$2" = "ps" ]; then
  if [ -f docker-compose.yml ]; then
    echo "c0ffee"
    exit 0
  fi
  echo "no configuration file provided: not found" >&2
  exit 1
fi
exit 0
''';

const _fakeGcloud = r'''#!/bin/sh
echo "$(pwd -P)|gcloud $*" >> "$FAKE_LOG"
if [ "$1" = "artifacts" ] && [ "$2" = "repositories" ] && [ "$3" = "list" ]; then
  echo "[]"
fi
if [ "$1" = "artifacts" ] && [ "$2" = "docker" ] && [ "$3" = "images" ]; then
  echo "sha256:c0ffee"
fi
if [ "$1" = "run" ] && [ "$2" = "services" ] && [ "$3" = "replace" ]; then
  cp "$4" "$FAKE_LOG.service.yaml"
fi
if [ "$1" = "run" ] && [ "$2" = "services" ] && [ "$3" = "describe" ]; then
  echo "https://my-service-abc-ew.a.run.app"
fi
if [ "$1" = "projects" ] && [ "$2" = "describe" ]; then
  echo "123456"
fi
if [ "$1" = "storage" ] && [ "$2" = "buckets" ] && [ "$3" = "describe" ]; then
  echo "not found: 404" >&2
  exit 1
fi
if [ "$1" = "auth" ] && [ "$2" = "print-identity-token" ]; then
  echo "fake-token"
fi
exit 0
''';

void main() {
  late Directory top;
  late String projectPath;

  /// [projectPath] as the fakes print it (macOS temp folders are links).
  late String projectRealPath;
  late File log;
  late ShellEnvironment env;

  setUp(() async {
    top = await Directory.systemTemp.createTemp('gcr_project_shell_');
    var bin = Directory(join(top.path, 'bin'))..createSync();
    for (var entry in {'docker': _fakeDocker, 'gcloud': _fakeGcloud}.entries) {
      var file = File(join(bin.path, entry.key));
      await file.writeAsString(entry.value);
      await runExecutableArguments('chmod', ['+x', file.path]);
    }
    log = File(join(top.path, 'fake.log'));
    env = ShellEnvironment()
      ..paths.prepend(bin.path)
      ..vars['FAKE_LOG'] = log.path;
    // Never the real docker or gcloud.
    expect(await which('docker', environment: env), join(bin.path, 'docker'));
    expect(await which('gcloud', environment: env), join(bin.path, 'gcloud'));
    shellEnvironment = env;

    // The compose project: a dart package with a generated version file of
    // an older version, the current directory being another package.
    projectPath = join(top.path, 'my_gcr');
    await Directory(join(projectPath, 'lib', 'src')).create(recursive: true);
    await File(
      join(projectPath, 'docker-compose.yml'),
    ).writeAsString('services: {}\n');
    await File(
      join(projectPath, 'pubspec.yaml'),
    ).writeAsString('name: my_gcr\nversion: 1.2.3\n');
    await File(join(projectPath, 'lib', 'src', 'version.dart')).writeAsString(
      "/// Generated - do not edit\nlibrary;\nimport 'package:pub_semver/pub_semver.dart';\n"
      "const packageVersionText = '1.0.0';\n"
      'final packageVersion = Version.parse(packageVersionText);\n',
    );
    projectRealPath = Directory(projectPath).resolveSymbolicLinksSync();
  });

  tearDown(() async {
    shellEnvironment = null;
    await top.delete(recursive: true);
  });

  GcrProject newProject() => GcrProject(
    path: projectPath,
    options: GcrProjectOptions(
      projectId: 'demo-gcr-build-test',
      region: gcrRegionBelgium,
      name: 'my-repo',
      image: 'my_image',
      serviceName: 'my-service',
    ),
  );

  List<String> calls() => log.existsSync() ? log.readAsLinesSync() : [];

  test('kill lists and kills the containers of the project path', () async {
    await newProject().kill();
    expect(calls(), [
      '$projectRealPath|docker compose ps -q',
      '$projectRealPath|docker compose kill',
    ]);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('buildAndDeploy generates the version of the project path', () async {
    await newProject().buildAndDeploy();
    expect(
      File(join(projectPath, 'lib', 'src', 'version.dart')).readAsStringSync(),
      contains("const packageVersionText = '1.2.3'"),
    );
    var dockerCalls = calls().where((call) => call.contains('|docker '));
    expect(dockerCalls, contains('$projectRealPath|docker compose build'));
    // gcloud never reaches a real project: the fake answered.
    expect(
      calls().where((call) => call.contains('|gcloud run deploy')),
      hasLength(1),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'cloudBuildAndReplaceService builds on Cloud Build, deploys by digest',
    () async {
      const image =
          'europe-west1-docker.pkg.dev/demo-gcr-build-test/my-repo/my_image';
      final deployed = await newProject().cloudBuildAndReplaceService(
        const GcrServiceSpec(
          image: 'not used',
          maxInstances: 2,
          volumes: [
            GcrStorageVolume(
              name: 'models',
              bucket: 'my-bucket',
              mountPath: '/models',
              onlyDir: 'face',
            ),
          ],
        ),
        contextPath: 'build/docker',
      );
      expect(deployed, '$image@sha256:c0ffee');
      final gcloudCalls = calls()
          .where((call) => call.contains('|gcloud '))
          .map((call) => call.split('|gcloud ').last)
          .toList();
      final yamlPath = join(projectPath, 'build', 'gcr', 'my-service.yaml');
      expect(gcloudCalls, [
        'artifacts repositories list --project=demo-gcr-build-test --format json',
        [
          'artifacts repositories create my-repo --repository-format=docker',
          '--location=europe-west1 --project=demo-gcr-build-test',
        ].join(' '),
        [
          'builds submit ${join(projectPath, 'build', 'docker')}',
          '--tag $image:latest --project demo-gcr-build-test',
        ].join(' '),
        [
          'artifacts docker images describe $image:latest',
          '--project demo-gcr-build-test',
          '--format value(image_summary.digest)',
        ].join(' '),
        [
          'run services replace $yamlPath',
          '--project demo-gcr-build-test --region europe-west1',
        ].join(' '),
      ]);
      final service =
          jsonDecode(File('${log.path}.service.yaml').readAsStringSync())
              as Map;
      final template = (service['spec'] as Map)['template'] as Map;
      final container =
          ((template['spec'] as Map)['containers'] as List).single as Map;
      expect(container['image'], '$image@sha256:c0ffee');
      expect(
        ((template['metadata'] as Map)['annotations']
            as Map)['autoscaling.knative.dev/maxScale'],
        '2',
      );
      expect(
        await newProject().serviceUrl(),
        Uri.parse('https://my-service-abc-ew.a.run.app'),
      );
      expect(await gcloudIdentityToken(), 'fake-token');
      await newProject().addInvoker(
        'serviceAccount:123-compute@developer.gserviceaccount.com',
      );
      expect(
        calls().last.split('|gcloud ').last,
        [
          'run services add-iam-policy-binding my-service',
          '--member serviceAccount:123-compute@developer.gserviceaccount.com',
          '--role roles/run.invoker',
          '--project demo-gcr-build-test --region europe-west1',
        ].join(' '),
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('GcrStorageBucket creates, opens to the service, uploads', () async {
    final bucket = GcrStorageBucket(
      projectId: 'demo-gcr-build-test',
      name: 'my-bucket',
      location: gcrRegionBelgium,
    );
    await bucket.createIfMissing();
    expect(
      await bucket.allowDefaultComputeServiceAccountToRead(),
      '123456-compute@developer.gserviceaccount.com',
    );
    await bucket.upload('model.onnx', 'face/model.onnx');
    expect(calls().map((call) => call.split('|gcloud ').last), [
      [
        'storage buckets describe gs://my-bucket',
        '--project demo-gcr-build-test --format value(name)',
      ].join(' '),
      [
        'storage buckets create gs://my-bucket --project demo-gcr-build-test',
        '--location europe-west1 --uniform-bucket-level-access',
      ].join(' '),
      'projects describe demo-gcr-build-test --format value(projectNumber)',
      [
        'storage buckets add-iam-policy-binding gs://my-bucket',
        '--member serviceAccount:123456-compute@developer.gserviceaccount.com',
        '--role roles/storage.objectViewer',
      ].join(' '),
      'storage cp model.onnx gs://my-bucket/face/model.onnx',
    ]);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'gcrPrepareDartExeDockerContext compiles for linux and copies files',
    () async {
      await Directory(join(projectPath, 'bin')).create();
      await File(
        join(projectPath, 'bin', 'server.dart'),
      ).writeAsString('void main() {}\n');
      await File(
        join(projectPath, 'Dockerfile'),
      ).writeAsString('FROM scratch\n');
      await File(join(projectPath, 'libfoo.so')).writeAsString('fake');
      final context = await gcrPrepareDartExeDockerContext(
        contextPath: join('build', 'docker'),
        packagePath: projectPath,
        files: {'lib/libfoo.so': 'libfoo.so'},
      );
      expect(context, join(projectPath, 'build', 'docker'));
      expect(File(join(context, 'bin', 'server')).existsSync(), isTrue);
      expect(
        File(join(context, 'Dockerfile')).readAsStringSync(),
        'FROM scratch\n',
      );
      expect(
        File(join(context, 'lib', 'libfoo.so')).readAsStringSync(),
        'fake',
      );
    },
    // dart compile exe.
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
