@TestOn('vm')
library;

import 'package:tekartik_common_build/common_app_builder.dart';
import 'package:tekartik_jaspr_build/jaspr_build.dart';
import 'package:test/test.dart';

import 'src/site_fixture.dart';

/// A generated `lib/src/version.dart` at [version].
String _versionFile(String version) =>
    '''
/// Generated - do not edit
library;

import 'package:pub_semver/pub_semver.dart';

/// Package version text
const packageVersionText = '$version';

/// Package version
final packageVersion = Version.parse(packageVersionText);
''';

void main() {
  // What [JasprSite.build] runs first, the rest needs jaspr.
  group('JasprSite version file', () {
    late SiteFixture package;
    late JasprSite site;
    setUp(() async {
      package = await SiteFixture.create();
      package.file(
        'pubspec.yaml',
        'name: my_site\nversion: 1.2.3\n'
            'dependencies:\n  pub_semver: ">=2.1.0"\n',
      );
      site = JasprSite(path: package.path, definePrefix: 'MY', flavors: []);
    });
    tearDown(() async {
      await package.delete();
    });

    test('a CommonAppBuilder of the site', () {
      expect(site, isA<CommonAppBuilder>());
      expect(site.path, package.path);
    });

    test('written from the pubspec when the site has one', () async {
      package.file('lib/src/version.dart', _versionFile('1.0.0'));
      await site.generateVersionIfNeeded();
      expect(
        package.read('lib/src/version.dart'),
        contains("const packageVersionText = '1.2.3';"),
      );
    });

    test('none created for a site without one', () async {
      await site.generateVersionIfNeeded();
      expect(package.exists('lib/src/version.dart'), isFalse);
    });
  });
}
