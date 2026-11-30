import 'package:tekartik_flutter_todo_scenario/todo_store_test.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';

void main() {
  // One object: the data of a memory store lives in it.
  var store = TodoStoreMemory();
  todoStoreTests(() => store);
}
