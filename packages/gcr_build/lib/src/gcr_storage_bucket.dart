import 'package:dev_build/shell.dart';

/// A Cloud Storage bucket holding files a Cloud Run service reads (models
/// mounted with a `GcrStorageVolume`, or downloaded at startup), managed
/// with the `gcloud storage` commands.
class GcrStorageBucket {
  /// Google Cloud project owning the bucket.
  final String projectId;

  /// Bucket name (without `gs://`, globally unique).
  final String name;

  /// Bucket location, best the region of the service (e.g. `europe-west1`):
  /// no cross-region transfer, lower latency.
  final String location;

  /// Whether commands show their output.
  final bool verbose;

  /// Creates the description of bucket [name] of [projectId] in
  /// [location]; [verbose] defaults to false.
  GcrStorageBucket({
    required this.projectId,
    required this.name,
    required this.location,
    bool? verbose,
  }) : verbose = verbose ?? false;

  Shell get _shell => Shell(verbose: verbose, commandVerbose: true);

  /// The `gs://` url of the bucket.
  String get url => 'gs://$name';

  /// The `gs://` url of the object [objectName] of the bucket.
  String objectUrl(String objectName) => '$url/$objectName';

  /// Whether the bucket exists (and the account can see it), via `gcloud
  /// storage buckets describe`.
  Future<bool> exists() async {
    try {
      await _shell.run(
        'gcloud storage buckets describe $url --project $projectId '
        '--format value(name)',
      );
      return true;
    } on ShellException catch (_) {
      return false;
    }
  }

  /// Creates the bucket in [location] with uniform bucket-level access,
  /// unless it [exists].
  Future<void> createIfMissing() async {
    if (await exists()) {
      return;
    }
    await _shell.run(
      'gcloud storage buckets create $url --project $projectId '
      '--location $location --uniform-bucket-level-access',
    );
  }

  /// Lets [member] (e.g. `serviceAccount:<email>`) read the objects of the
  /// bucket (`roles/storage.objectViewer`).
  Future<void> allowRead(String member) async {
    await _shell.run(
      'gcloud storage buckets add-iam-policy-binding $url '
      '--member ${shellArgument(member)} --role roles/storage.objectViewer',
    );
  }

  /// Lets the default compute service account of [projectId]
  /// (`<project number>-compute@developer.gserviceaccount.com`, the identity
  /// of a Cloud Run service deployed without one) read the bucket.
  ///
  /// Returns the service account email.
  Future<String> allowDefaultComputeServiceAccountToRead() async {
    final projectNumber = (await _shell.run(
      'gcloud projects describe $projectId --format value(projectNumber)',
    )).outText.trim();
    if (projectNumber.isEmpty) {
      throw StateError('no project number for $projectId');
    }
    final email = '$projectNumber-compute@developer.gserviceaccount.com';
    await allowRead('serviceAccount:$email');
    return email;
  }

  /// Uploads the local file [localPath] as [objectName] (e.g.
  /// `models/model.onnx`), replacing it when it exists.
  Future<void> upload(String localPath, String objectName) async {
    await _shell.run(
      'gcloud storage cp ${shellArgument(localPath)} '
      '${shellArgument(objectUrl(objectName))}',
    );
  }
}
