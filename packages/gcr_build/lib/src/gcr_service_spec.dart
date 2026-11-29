/// A Cloud Storage bucket, or one folder of it, mounted in the container of
/// a Cloud Run service ([GcrServiceSpec.volumes]), through Cloud Storage
/// FUSE.
class GcrStorageVolume {
  /// Volume name, unique in the service (lowercase letters, digits and
  /// dashes).
  final String name;

  /// Bucket name (without `gs://`).
  final String bucket;

  /// Where the volume appears in the container (e.g. `/models`).
  final String mountPath;

  /// Folder of [bucket] to mount alone (`only-dir` mount option), or null
  /// for the whole bucket.
  final String? onlyDir;

  /// Whether the container can only read the volume (the default).
  final bool readOnly;

  /// Other Cloud Storage FUSE mount options, each `key=value` (e.g.
  /// `metadata-cache-ttl-secs=120`).
  final List<String> mountOptions;

  /// Creates a volume mounting [bucket] (or its [onlyDir] folder) at
  /// [mountPath], read only unless [readOnly] is false, with extra
  /// [mountOptions].
  const GcrStorageVolume({
    required this.name,
    required this.bucket,
    required this.mountPath,
    this.onlyDir,
    this.readOnly = true,
    this.mountOptions = const [],
  });

  /// All the mount options, [onlyDir] first, as the service yaml writes
  /// them (comma separated).
  String? get _mountOptionsText {
    final options = [
      if (onlyDir case final dir?) 'only-dir=$dir',
      ...mountOptions,
    ];
    return options.isEmpty ? null : options.join(',');
  }

  /// The `volumes` entry of the service yaml.
  Map<String, Object?> toVolumeJson() => {
    'name': name,
    'csi': {
      'driver': 'gcsfuse.run.googleapis.com',
      'readOnly': readOnly,
      'volumeAttributes': {
        'bucketName': bucket,
        'mountOptions': ?_mountOptionsText,
      },
    },
  };

  /// The `volumeMounts` entry of the container in the service yaml.
  Map<String, Object?> toVolumeMountJson() => {
    'name': name,
    'mountPath': mountPath,
  };
}

/// The container settings of a Cloud Run service deployed by
/// `GcrProjectExt.replaceService`: everything `gcloud run deploy` flags
/// would set, written as a service yaml (`gcloud run services replace`),
/// which also covers the volumes a gcloud without `--add-volume` cannot.
///
/// A null field is left out (the Cloud Run default applies).
class GcrServiceSpec {
  /// Full image reference (`<region>-docker.pkg.dev/...:tag` or `@sha256:`),
  /// or null for the last image pushed for the project (by digest, so every
  /// build makes a new revision).
  final String? image;

  /// Port the container listens on, given to it as `PORT` (8080).
  final int port;

  /// Cpu limit, e.g. `'1'`, `'2'`.
  final String? cpu;

  /// Memory limit, e.g. `'512Mi'`, `'1Gi'`.
  final String? memory;

  /// Instances kept running (0, the default, scales to zero when idle).
  final int? minInstances;

  /// Most instances started (a cost cap).
  final int? maxInstances;

  /// Requests an instance handles at once (1 for cpu bound work).
  final int? concurrency;

  /// Request timeout, in seconds.
  final int? timeoutSeconds;

  /// Whether the instance gets more cpu while starting (faster cold start).
  final bool? startupCpuBoost;

  /// Execution environment, `'gen1'` or `'gen2'`; `'gen2'` when null and
  /// [volumes] is not empty (volume mounts need it).
  final String? executionEnvironment;

  /// Environment variables of the container.
  final Map<String, String> environment;

  /// Cloud Storage volumes mounted in the container.
  final List<GcrStorageVolume> volumes;

  /// Creates a spec; see each field. [port] defaults to 8080, [environment]
  /// and [volumes] to none.
  const GcrServiceSpec({
    this.image,
    this.port = 8080,
    this.cpu,
    this.memory,
    this.minInstances,
    this.maxInstances,
    this.concurrency,
    this.timeoutSeconds,
    this.startupCpuBoost,
    this.executionEnvironment,
    this.environment = const {},
    this.volumes = const [],
  });

  /// The service yaml (knative `serving.knative.dev/v1` Service, as a json
  /// map: json is yaml) of [serviceName] running [image] (which wins over
  /// [GcrServiceSpec.image]).
  Map<String, Object?> toServiceJson({
    required String serviceName,
    required String image,
  }) {
    final environmentName =
        executionEnvironment ?? (volumes.isNotEmpty ? 'gen2' : null);
    final annotations = {
      'run.googleapis.com/execution-environment': ?environmentName,
      if (startupCpuBoost case final boost?)
        'run.googleapis.com/startup-cpu-boost': '$boost',
      if (minInstances case final count?)
        'autoscaling.knative.dev/minScale': '$count',
      if (maxInstances case final count?)
        'autoscaling.knative.dev/maxScale': '$count',
    };
    final limits = {'cpu': ?cpu, 'memory': ?memory};
    return {
      'apiVersion': 'serving.knative.dev/v1',
      'kind': 'Service',
      'metadata': {'name': serviceName},
      'spec': {
        'template': {
          if (annotations.isNotEmpty) 'metadata': {'annotations': annotations},
          'spec': {
            'containerConcurrency': ?concurrency,
            'timeoutSeconds': ?timeoutSeconds,
            'containers': [
              {
                'image': image,
                'ports': [
                  {'containerPort': port},
                ],
                if (limits.isNotEmpty) 'resources': {'limits': limits},
                if (environment.isNotEmpty)
                  'env': [
                    for (final entry in environment.entries)
                      {'name': entry.key, 'value': entry.value},
                  ],
                if (volumes.isNotEmpty)
                  'volumeMounts': [
                    for (final volume in volumes) volume.toVolumeMountJson(),
                  ],
              },
            ],
            if (volumes.isNotEmpty)
              'volumes': [for (final volume in volumes) volume.toVolumeJson()],
          },
        },
      },
    };
  }
}
