import 'package:flutter_driver/flutter_driver.dart';
import 'package:vm_service/vm_service.dart' show IsolateRef;
import 'package:vm_service/vm_service_io.dart';

/// The flutter_driver of the app at [vmServiceUri] (the `wsUri` of
/// `flutter run --machine`, `FlutterRunMachine.vmServiceUri`), connected to
/// its `main` isolate: an app may have others (the isolate of a database),
/// and right after a hot restart the new one can take a moment.
Future<FlutterDriver> connectFlutterDriverMain(String vmServiceUri) async {
  var service = await vmServiceConnectUri(vmServiceUri);
  int? isolateNumber;
  try {
    for (var i = 0; i < 50; i++) {
      var vm = await service.getVM();
      for (var isolate in vm.isolates ?? const <IsolateRef>[]) {
        if (isolate.name == 'main') {
          isolateNumber = int.tryParse(isolate.number ?? '');
        }
      }
      if (isolateNumber != null) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  } finally {
    await service.dispose();
  }
  return FlutterDriver.connect(
    dartVmServiceUrl: vmServiceUri,
    isolateNumber: isolateNumber,
    printCommunication: false,
    logCommunicationToFile: false,
  );
}
