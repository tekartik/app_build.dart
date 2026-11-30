import 'dart:convert';
import 'dart:io';

import 'package:process_run/shell.dart';

/// A connected device of `flutter devices --machine`.
class FlutterRunDevice {
  /// Device id, the `-d` of `flutter run` (`linux`, `chrome`,
  /// `emulator-5554`...).
  final String id;

  /// Device name.
  final String name;

  /// Platform, as `flutter create --platforms` names it: android, ios,
  /// macos, linux, windows or web.
  final String platform;

  /// A device [id] named [name] of [platform].
  FlutterRunDevice({
    required this.id,
    required this.name,
    required this.platform,
  });

  @override
  String toString() => '$id ($platform)';
}

/// The platform (android, ios, macos, linux, windows, web) of a
/// `targetPlatform` of `flutter devices --machine` (`android-arm64`,
/// `darwin`, `web-javascript`...), null when it is none of them.
String? flutterRunPlatformOfTarget(String targetPlatform) {
  if (targetPlatform.startsWith('android')) {
    return 'android';
  } else if (targetPlatform.startsWith('ios')) {
    return 'ios';
  } else if (targetPlatform.startsWith('darwin')) {
    return 'macos';
  } else if (targetPlatform.startsWith('linux')) {
    return 'linux';
  } else if (targetPlatform.startsWith('windows')) {
    return 'windows';
  } else if (targetPlatform.startsWith('web')) {
    return 'web';
  }
  return null;
}

/// The devices of the [output] of `flutter devices --machine` (a JSON list,
/// after possible other lines), the ones of an unknown platform left out.
List<FlutterRunDevice> decodeFlutterRunDevices(String output) {
  var start = output.indexOf('[');
  if (start < 0) {
    return [];
  }
  return [
    for (var device
        in (jsonDecode(output.substring(start)) as List).cast<Map>())
      if (flutterRunPlatformOfTarget(device['targetPlatform'] as String? ?? '')
          case var platform?)
        FlutterRunDevice(
          id: device['id'] as String,
          name: device['name'] as String? ?? '',
          platform: platform,
        ),
  ];
}

/// The connected devices (`flutter devices --machine`).
Future<List<FlutterRunDevice>> flutterRunDevices() async {
  var result = await Shell(verbose: false).run('flutter devices --machine');
  return decodeFlutterRunDevices(result.outText);
}

/// The device id of the host desktop, also its platform: linux, macos or
/// windows.
String get flutterHostDeviceId {
  if (Platform.isLinux) {
    return 'linux';
  } else if (Platform.isMacOS) {
    return 'macos';
  } else if (Platform.isWindows) {
    return 'windows';
  }
  throw UnsupportedError('No desktop host');
}
