// A web entry point for web_run_test.dart: prints a burst of lines right
// before it ends (Chrome may answer before it sends their console events).
// ignore_for_file: avoid_print

void main() {
  for (var i = 0; i < 2000; i++) {
    print('line $i');
  }
}
