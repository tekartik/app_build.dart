/// What a desktop release publishes: the packages and installers made for
/// download (`linux_package.dart`, `windows_package.dart`,
/// `macos_package.dart`, `inno_setup.dart`), each with its key, its size and
/// its SHA-256. The command `desktop_publish` lists them; it publishes
/// nothing yet.
library;

export 'src/desktop_publish.dart'
    show
        FlutterDesktopPublishFile,
        flutterDesktopPublishExtensions,
        flutterDesktopPublishFiles,
        flutterDesktopPublishIsOfVersion,
        flutterDesktopPublishKeyOf,
        flutterDesktopPublishMarkdown,
        flutterDesktopPublishVersionOf;
