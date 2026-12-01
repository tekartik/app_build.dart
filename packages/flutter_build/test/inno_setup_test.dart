@TestOn('vm')
library;

import 'dart:io';

import 'package:path/path.dart';
import 'package:tekartik_flutter_build/inno_setup.dart';
import 'package:test/test.dart';

void main() {
  test('the installer script', () {
    const info = InnoSetupInfo(
      appId: '11111111-2222-3333-4444-555555555555',
      name: 'My App',
      version: '1.2.3+4',
      fileVersion: '1.2.3.4',
      publisher: 'Me',
      publisherUrl: 'https://example.com/',
      executable: 'my_app.exe',
      sourceDir: r'C:\out\my_app-1.2.3+4-windows-x64',
      outputDir: r'C:\out',
      outputBaseName: 'my_app-1.2.3+4-windows-x64-setup',
    );
    expect(
      info.outputPath,
      join(r'C:\out', 'my_app-1.2.3+4-windows-x64-setup.exe'),
    );
    var lines = innoSetupScript(info).split('\r\n');
    expect(
      lines,
      containsAll([
        '[Setup]',
        // `{{`: a literal brace.
        'AppId={{11111111-2222-3333-4444-555555555555}',
        'AppName=My App',
        'AppVersion=1.2.3+4',
        'AppPublisherURL=https://example.com/',
        'VersionInfoVersion=1.2.3.4',
        r'DefaultDirName={autopf}\My App',
        // For the user: no administrator rights.
        'PrivilegesRequired=lowest',
        // A 64-bit installer, as the app is (Inno Setup 7).
        'SetupArchitecture=x64',
        'ArchitecturesAllowed=x64compatible',
        'ArchitecturesInstallIn64BitMode=x64compatible',
        r'OutputDir=C:\out',
        'OutputBaseFilename=my_app-1.2.3+4-windows-x64-setup',
        r'UninstallDisplayIcon={app}\my_app.exe',
        r'Name: "{autoprograms}\My App"; Filename: "{app}\my_app.exe"',
      ]),
    );
    // Optional values left out.
    expect(lines.where((line) => line.startsWith('AppSupportURL')), isEmpty);
    expect(lines.where((line) => line.startsWith('SetupIconFile')), isEmpty);
    expect(lines, isNot(contains('[Registry]')));
    // The whole folder, as it is; started at the end, not when silent.
    var files =
        r'Source: "C:\out\my_app-1.2.3+4-windows-x64\*"; DestDir: "{app}"; '
        'Flags: ignoreversion recursesubdirs createallsubdirs';
    var run =
        r'Filename: "{app}\my_app.exe"; '
        'Description: "{cm:LaunchProgram,My App}"; '
        'Flags: nowait postinstall skipifsilent';
    expect(lines, containsAll([files, run]));
  });

  test('the start at login, removed by the uninstaller', () {
    const info = InnoSetupInfo(
      appId: '11111111-2222-3333-4444-555555555555',
      name: 'My "App"',
      version: '1.0.0',
      fileVersion: '1.0.0.0',
      publisher: 'Me',
      executable: 'my_app.exe',
      sourceDir: r'C:\out\my_app',
      outputDir: r'C:\out',
      outputBaseName: 'my_app-setup',
      runValueName: 'com.example.my_app',
    );
    var lines = innoSetupScript(info).split('\r\n');
    const value =
        'ValueType: none; ValueName: "com.example.my_app"; '
        'Flags: uninsdeletevalue dontcreatekey';
    const runKey =
        r'Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"';
    const approvedKey =
        r'Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion'
        r'\Explorer\StartupApproved\Run"';
    expect(
      lines,
      containsAll(['[Registry]', '$runKey; $value', '$approvedKey; $value']),
    );
    // A quote in a quoted value is doubled.
    expect(
      lines,
      contains(
        r'Name: "{autoprograms}\My ""App"""; Filename: "{app}\my_app.exe"',
      ),
    );
  });

  test('the compiler: the one of version 7', () {
    var root = Directory.systemTemp.createTempSync('inno_setup');
    addTearDown(() => root.deleteSync(recursive: true));
    String compilerOf(String programs, String folder) {
      var compiler = File(join(root.path, programs, folder, 'ISCC.exe'));
      compiler.createSync(recursive: true);
      return compiler.path;
    }

    String at(String programs) => join(root.path, programs);

    // Version 6 alone (where winget puts it for the user): not used.
    compilerOf(join('local', 'Programs'), 'Inno Setup 6');
    var environment = {'LOCALAPPDATA': at('local'), 'ProgramFiles': at('all')};
    expect(innoSetupCompiler(environment: environment), isNull);
    // Version 7 for the user, then for all users: found, this one first.
    var forUser = compilerOf(join('local', 'Programs'), innoSetupFolderName);
    expect(innoSetupCompiler(environment: environment), forUser);
    var forAll = compilerOf('all', innoSetupFolderName);
    expect(innoSetupCompiler(environment: environment), forAll);
    expect(innoSetupFolderName, 'Inno Setup 7');
  });

  test('no compiler: a StateError', () async {
    const info = InnoSetupInfo(
      appId: '11111111-2222-3333-4444-555555555555',
      name: 'My App',
      version: '1.0.0',
      fileVersion: '1.0.0.0',
      publisher: 'Me',
      executable: 'my_app.exe',
      sourceDir: 'in',
      outputDir: 'out',
      outputBaseName: 'my_app-setup',
    );
    if (innoSetupCompiler() == null) {
      await expectLater(innoSetupBuild(info), throwsStateError);
    }
  });
}
