/// A Windows installer made with Inno Setup 7 for a Flutter desktop app:
/// the script written from an `InnoSetupInfo`, compiled by `ISCC.exe`
/// (`winget install JRSoftware.InnoSetup.7`), usually of the folder made by
/// `flutterWindowsPackage` (`windows_package.dart`).
library;

export 'src/inno_setup.dart'
    show
        InnoSetupInfo,
        innoSetupBuild,
        innoSetupCompiler,
        innoSetupFolderName,
        innoSetupScript;
