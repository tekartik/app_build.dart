/// A Windows installer made with Inno Setup 7 (<https://jrsoftware.org>,
/// `winget install JRSoftware.InnoSetup.7`): the script written from an
/// [InnoSetupInfo], compiled by its command line compiler `ISCC.exe`.
///
/// Inno Setup 7 and not 6: the installer is a 64-bit program, as the app
/// (`SetupArchitecture`, unknown to Inno Setup 6, which makes a 32-bit one).
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:process_run/shell.dart';

/// What the installer of a Windows app is.
class InnoSetupInfo {
  /// Its identity for Windows, a GUID (`0233DBBD-...`, no braces) that
  /// never changes: an installer with the same one updates the app
  /// installed.
  final String appId;

  /// The name shown (the installer, the start menu, the apps list).
  final String name;

  /// The version shown (`1.2.3+4`).
  final String version;

  /// The four numbers of [version] (`1.2.3.4`), the version of the
  /// installer file (`flutterWindowsFileVersion` of `windows_package.dart`).
  final String fileVersion;

  /// Who makes it.
  final String publisher;

  /// The page of the publisher, optional.
  final String? publisherUrl;

  /// The page of the app, optional.
  final String? supportUrl;

  /// The executable started, in [sourceDir] (`my_app.exe`).
  final String executable;

  /// The folder to install: all of it, as it is (the folder of
  /// `flutterWindowsPackage`, the Visual C++ runtime next to the app).
  final String sourceDir;

  /// Where the installer is written.
  final String outputDir;

  /// The name of the installer, without `.exe`.
  final String outputBaseName;

  /// The icon of the installer (an `.ico`), optional.
  final String? iconPath;

  /// The name of the value the app writes in the user's `Run` key when it
  /// starts at login (its id), deleted by the uninstaller with its
  /// `StartupApproved` twin; null when the app never starts at login.
  final String? runValueName;

  /// An installer of [name] [version].
  const InnoSetupInfo({
    required this.appId,
    required this.name,
    required this.version,
    required this.fileVersion,
    required this.publisher,
    required this.executable,
    required this.sourceDir,
    required this.outputDir,
    required this.outputBaseName,
    this.publisherUrl,
    this.supportUrl,
    this.iconPath,
    this.runValueName,
  });

  /// The installer made.
  String get outputPath => join(outputDir, '$outputBaseName.exe');
}

/// [text] in a quoted value of a script section (`Name: "..."`): a quote
/// is doubled.
String _quoted(String text) => '"${text.replaceAll('"', '""')}"';

/// The keys of the user where a program starts at login, and where Windows
/// keeps whether the user allowed it (Task Manager's startup apps).
const _runKey = r'Software\Microsoft\Windows\CurrentVersion\Run';
const _startupApprovedRunKey =
    r'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
    r'\Run';

/// The Inno Setup script of [info]: an installer for the user (no
/// administrator rights: `%LOCALAPPDATA%\Programs\<name>`; for all users
/// with `/ALLUSERS`), in English and French, a 64-bit program for 64-bit
/// Windows 10 and later, with a start menu entry, an optional desktop icon
/// and its uninstaller. Run over a version installed (by a 32-bit
/// installer of Inno Setup 6 too), it closes the app and replaces it.
///
/// Silent (`/VERYSILENT /SUPPRESSMSGBOXES /NORESTART`), it installs without
/// a question and starts nothing; its uninstaller
/// (`{app}\unins000.exe /VERYSILENT`) removes every file it installed.
String innoSetupScript(InnoSetupInfo info) {
  var exe = info.executable;
  // An entry of a section: its parameters.
  String entry(List<String> parameters) => parameters.join('; ');
  const header =
      '; Written by innoSetupScript (tekartik_flutter_build): change its '
      'InnoSetupInfo, not this file.';
  return [
    header,
    '[Setup]',
    // `{{` is a literal brace.
    'AppId={{${info.appId}}',
    'AppName=${info.name}',
    'AppVersion=${info.version}',
    'AppVerName=${info.name} ${info.version}',
    'AppPublisher=${info.publisher}',
    if (info.publisherUrl != null) 'AppPublisherURL=${info.publisherUrl}',
    if (info.supportUrl != null) 'AppSupportURL=${info.supportUrl}',
    'VersionInfoVersion=${info.fileVersion}',
    'DefaultDirName={autopf}\\${info.name}',
    'DisableProgramGroupPage=yes',
    'PrivilegesRequired=lowest',
    'PrivilegesRequiredOverridesAllowed=commandline',
    // The installer and its uninstaller: 64-bit programs (Inno Setup 7).
    'SetupArchitecture=x64',
    'ArchitecturesAllowed=x64compatible',
    'ArchitecturesInstallIn64BitMode=x64compatible',
    'MinVersion=10.0',
    'OutputDir=${info.outputDir}',
    'OutputBaseFilename=${info.outputBaseName}',
    if (info.iconPath != null) 'SetupIconFile=${info.iconPath}',
    'UninstallDisplayIcon={app}\\$exe',
    'UninstallDisplayName=${info.name}',
    'Compression=lzma2/max',
    'SolidCompression=yes',
    'WizardStyle=modern',
    // Over a version that runs: closed first, its files then free to
    // replace.
    'CloseApplications=yes',
    'RestartApplications=no',
    '',
    '[Languages]',
    'Name: "english"; MessagesFile: "compiler:Default.isl"',
    'Name: "french"; MessagesFile: "compiler:Languages\\French.isl"',
    '',
    '[Tasks]',
    entry([
      'Name: "desktopicon"',
      'Description: "{cm:CreateDesktopIcon}"',
      'GroupDescription: "{cm:AdditionalIcons}"',
      'Flags: unchecked',
    ]),
    '',
    '[Files]',
    entry([
      'Source: ${_quoted('${info.sourceDir}\\*')}',
      'DestDir: "{app}"',
      'Flags: ignoreversion recursesubdirs createallsubdirs',
    ]),
    '',
    '[Icons]',
    entry([
      'Name: ${_quoted('{autoprograms}\\${info.name}')}',
      'Filename: ${_quoted('{app}\\$exe')}',
    ]),
    entry([
      'Name: ${_quoted('{autodesktop}\\${info.name}')}',
      'Filename: ${_quoted('{app}\\$exe')}',
      'Tasks: desktopicon',
    ]),
    '',
    '[Run]',
    entry([
      'Filename: ${_quoted('{app}\\$exe')}',
      'Description: ${_quoted('{cm:LaunchProgram,${info.name}}')}',
      'Flags: nowait postinstall skipifsilent',
    ]),
    '',
    // The start at login the app may have set: nothing written, the value
    // deleted at the uninstall (the key kept).
    if (info.runValueName case var value?) ...[
      '[Registry]',
      for (var key in [_runKey, _startupApprovedRunKey])
        entry([
          'Root: HKCU',
          'Subkey: ${_quoted(key)}',
          'ValueType: none',
          'ValueName: ${_quoted(value)}',
          'Flags: uninsdeletevalue dontcreatekey',
        ]),
      '',
    ],
  ].join('\r\n');
}

/// The folder Inno Setup 7 is installed in, under `Program Files` (for all
/// users; `Program Files (x86)` for its 32-bit edition) or
/// `%LOCALAPPDATA%\Programs` (for the user). Inno Setup 6 has its own
/// (`Inno Setup 6`), never looked at.
const innoSetupFolderName = 'Inno Setup 7';

/// The Inno Setup 7 compiler (`ISCC.exe`): where its installer puts it
/// (for all users, for the user), else the one on the PATH; null when it
/// is not installed. [environment]: the variables read (`ProgramFiles`,
/// `ProgramFiles(x86)`, `LOCALAPPDATA`, the PATH), the ones of the process
/// by default.
String? innoSetupCompiler({Map<String, String>? environment}) {
  var variables = environment ?? Platform.environment;
  for (var root in [
    ?variables['ProgramFiles'],
    ?variables['ProgramFiles(x86)'],
    if (variables['LOCALAPPDATA'] case var local?) join(local, 'Programs'),
  ]) {
    var compiler = File(join(root, innoSetupFolderName, 'ISCC.exe'));
    if (compiler.existsSync()) {
      return compiler.path;
    }
  }
  return environment == null
      ? whichSync('ISCC')
      : whichSync(
          'ISCC',
          environment: environment,
          includeParentEnvironment: false,
        );
}

/// Compiles the installer of [info]: its script written next to it
/// (`<outputBaseName>.iss`), then [compiler] ([innoSetupCompiler]) run.
/// Returns the installer ([InnoSetupInfo.outputPath]). A [StateError] when
/// Inno Setup 7 is not installed.
Future<String> innoSetupBuild(InnoSetupInfo info, {String? compiler}) async {
  compiler ??= innoSetupCompiler();
  if (compiler == null) {
    throw StateError(
      'Inno Setup 7 is not installed: winget install JRSoftware.InnoSetup.7',
    );
  }
  await Directory(info.outputDir).create(recursive: true);
  var script = File(join(info.outputDir, '${info.outputBaseName}.iss'));
  await script.writeAsString(innoSetupScript(info));
  await Shell(
    verbose: false,
  ).runExecutableArguments(compiler, ['/Q', script.path]);
  return info.outputPath;
}
