import 'package:tekartik_flutter_build/flutter_run_machine.dart';
import 'package:test/test.dart';

void main() {
  test('decodeFlutterMachineLine', () {
    expect(
      decodeFlutterMachineLine(
        '[{"event":"app.debugPort","params":{"appId":"a","wsUri":"ws://x/ws"}}]',
      ),
      {
        'event': 'app.debugPort',
        'params': {'appId': 'a', 'wsUri': 'ws://x/ws'},
      },
    );
    expect(decodeFlutterMachineLine('[{"id":1,"result":{"code":0}}]'), {
      'id': 1,
      'result': {'code': 0},
    });
    expect(decodeFlutterMachineLine('Launching lib/main.dart'), isNull);
    expect(decodeFlutterMachineLine('[{not json}]'), isNull);
  });

  test('decodeFlutterRunDevices', () {
    var devices = decodeFlutterRunDevices('''
Some line before
[
  {"name": "Linux", "id": "linux", "targetPlatform": "linux-x64"},
  {"name": "Chrome", "id": "chrome", "targetPlatform": "web-javascript"},
  {"name": "Pixel", "id": "emulator-5554", "targetPlatform": "android-arm64"},
  {"name": "Mac", "id": "macos", "targetPlatform": "darwin"},
  {"name": "Fuchsia", "id": "f", "targetPlatform": "fuchsia-x64"}
]''');

    expect(devices.map((device) => '$device').toList(), [
      'linux (linux)',
      'chrome (web)',
      'emulator-5554 (android)',
      'macos (macos)',
    ]);
    expect(devices.first.name, 'Linux');
    expect(decodeFlutterRunDevices('no device'), isEmpty);
  });
}
