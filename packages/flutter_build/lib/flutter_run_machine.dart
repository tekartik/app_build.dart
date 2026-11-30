/// A flutter app run in debug by a tool: `flutter run --machine` launched
/// on a device and controlled through its daemon protocol ([FlutterRunMachine]:
/// the VM service uri of the app, hot reload, hot restart, stop), and the
/// connected devices ([flutterRunDevices]).
///
/// io only, the app itself never imports it. Driving the app once launched
/// (flutter_driver) is in `tekartik_flutter_driver_build`.
library;

export 'src/flutter_run/flutter_run_devices.dart'
    show
        FlutterRunDevice,
        decodeFlutterRunDevices,
        flutterHostDeviceId,
        flutterRunDevices,
        flutterRunPlatformOfTarget;
export 'src/flutter_run/flutter_run_machine.dart'
    show FlutterRunMachine, decodeFlutterMachineLine;
