/// Packages the macOS release of a Flutter desktop app for download: a
/// `.zip` of its `.app` and a `.dmg` (macOS only: `ditto`, `hdiutil`).
library;

export 'src/macos_package.dart'
    show
        FlutterMacosPackageFile,
        FlutterMacosPackageInfo,
        flutterMacosPackage,
        flutterMacosReleaseAppDir;
