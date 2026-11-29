import 'package:tekartik_gcr_build/gcr.dart';
import 'package:test/test.dart';

void main() {
  Map<String, Object?> templateOf(Map<String, Object?> service) =>
      (service['spec'] as Map)['template'] as Map<String, Object?>;
  Map<String, Object?> templateSpecOf(Map<String, Object?> service) =>
      templateOf(service)['spec'] as Map<String, Object?>;
  Map<String, Object?> containerOf(Map<String, Object?> service) =>
      (templateSpecOf(service)['containers'] as List).single
          as Map<String, Object?>;

  test('minimal spec: image and port only', () {
    final service = const GcrServiceSpec().toServiceJson(
      serviceName: 'my-service',
      image: 'my-image@sha256:abc',
    );
    expect(service['apiVersion'], 'serving.knative.dev/v1');
    expect(service['kind'], 'Service');
    expect(service['metadata'], {'name': 'my-service'});
    expect(templateOf(service).containsKey('metadata'), isFalse);
    expect(templateSpecOf(service).keys, ['containers']);
    expect(containerOf(service), {
      'image': 'my-image@sha256:abc',
      'ports': [
        {'containerPort': 8080},
      ],
    });
  });

  test('limits, scaling, environment and a bucket folder volume', () {
    final service = const GcrServiceSpec(
      image: 'ignored',
      cpu: '1',
      memory: '1Gi',
      minInstances: 0,
      maxInstances: 2,
      concurrency: 1,
      timeoutSeconds: 60,
      startupCpuBoost: true,
      environment: {'MODEL_DIR': '/models'},
      volumes: [
        GcrStorageVolume(
          name: 'models',
          bucket: 'my-bucket',
          mountPath: '/models',
          onlyDir: 'face',
          mountOptions: ['metadata-cache-ttl-secs=120'],
        ),
      ],
    ).toServiceJson(serviceName: 'my-service', image: 'my-image:latest');
    expect(templateOf(service)['metadata'], {
      'annotations': {
        // Volume mounts need gen2.
        'run.googleapis.com/execution-environment': 'gen2',
        'run.googleapis.com/startup-cpu-boost': 'true',
        'autoscaling.knative.dev/minScale': '0',
        'autoscaling.knative.dev/maxScale': '2',
      },
    });
    final templateSpec = templateSpecOf(service);
    expect(templateSpec['containerConcurrency'], 1);
    expect(templateSpec['timeoutSeconds'], 60);
    expect(templateSpec['volumes'], [
      {
        'name': 'models',
        'csi': {
          'driver': 'gcsfuse.run.googleapis.com',
          'readOnly': true,
          'volumeAttributes': {
            'bucketName': 'my-bucket',
            'mountOptions': 'only-dir=face,metadata-cache-ttl-secs=120',
          },
        },
      },
    ]);
    final container = containerOf(service);
    expect(container['image'], 'my-image:latest');
    expect(container['resources'], {
      'limits': {'cpu': '1', 'memory': '1Gi'},
    });
    expect(container['env'], [
      {'name': 'MODEL_DIR', 'value': '/models'},
    ]);
    expect(container['volumeMounts'], [
      {'name': 'models', 'mountPath': '/models'},
    ]);
  });

  test('whole bucket, writable, explicit execution environment', () {
    const volume = GcrStorageVolume(
      name: 'data',
      bucket: 'my-bucket',
      mountPath: '/data',
      readOnly: false,
    );
    expect(volume.toVolumeJson(), {
      'name': 'data',
      'csi': {
        'driver': 'gcsfuse.run.googleapis.com',
        'readOnly': false,
        'volumeAttributes': {'bucketName': 'my-bucket'},
      },
    });
    final service = const GcrServiceSpec(
      executionEnvironment: 'gen1',
    ).toServiceJson(serviceName: 'my-service', image: 'my-image');
    expect(templateOf(service)['metadata'], {
      'annotations': {'run.googleapis.com/execution-environment': 'gen1'},
    });
  });

  test('GcrProjectOptions.imagePath', () {
    final options = GcrProjectOptions(
      projectId: 'my-project',
      region: gcrRegionBelgium,
      name: 'my-repo',
      image: 'my-image',
      serviceName: 'my-service',
    );
    expect(
      options.imagePath,
      'europe-west1-docker.pkg.dev/my-project/my-repo/my-image',
    );
  });
}
