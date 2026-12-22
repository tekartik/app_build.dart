/// Headless Chrome driven through the DevTools protocol, with a local static
/// site server: open a page, evaluate scripts, watch its events (a crash
/// included), capture screenshots. Dart VM only.
///
/// [HeadlessChrome] starts Chrome in a temporary profile, [DevToolsChrome]
/// too, headless or in a window ([ChromeDisplay]: on a [VirtualDisplay] or on
/// the desktop), [CdpSession] talks to a page, [StaticSiteServer] serves a
/// build folder on a free local port. [withPageImages] captures pages at a
/// given size into pngs (share images, icons; [captureFaviconIco]).
///
/// The `main` of a command line tool calls [closeChromeOnSignal]: stopped, it
/// leaves no Chrome behind. What a killed one left (its profile, in the
/// temporary folder) is deleted by the next tool that opens a Chrome.
library;

export 'package:tekartik_app_io_launcher/launcher.dart'
    show findChromeExecutable;
export 'src/devtools_chrome.dart' show ChromeDisplay, DevToolsChrome;
export 'src/headless_chrome.dart'
    show
        ScreenshotView,
        screenshotDesktop,
        screenshotMobile,
        screenshotDesktopDark,
        CdpException,
        CdpEvent,
        CdpSession,
        HeadlessChrome,
        PageScreenshotter,
        pngSize;
export 'src/page_images.dart'
    show PageImageCapture, captureFaviconIco, withPageImages, writeSvgWebIcons;
export 'src/static_site_server.dart'
    show StaticSitePages, StaticSiteServer, staticSiteFileOfPath;
export 'src/tool_stop.dart' show closeChromeOnSignal;
export 'src/virtual_display.dart' show VirtualDisplay;
