import 'package:flutter_test/flutter_test.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';

void main() {
  late TodoStoreMemory store;
  late TodoController controller;

  setUp(() async {
    store = TodoStoreMemory();
    controller = TodoController(store);
    await controller.open();
  });

  test('a new store gets the demo data, once', () async {
    expect((await store.getLists()).map((list) => '$list'), [
      'Groceries (3 tasks, 1 done)',
      'Work (1 tasks, 1 done)',
    ]);
    var groceries = (await store.getLists()).first;
    expect((await store.getTasks(groceries.id)).map((task) => '$task'), [
      'Milk (done)',
      'Bread',
      'Coffee',
    ]);

    await controller.close();
    await controller.open();
    expect((await store.getLists()).length, 2);
  });

  test('reset', () async {
    await controller.addList('Other');
    expect((await store.getLists()).length, 3);

    await controller.reset();

    expect((await store.getLists()).map((list) => list.name), [
      'Groceries',
      'Work',
    ]);
  });

  test('streams emit now and after each change', () async {
    var lists = <List<String>>[];
    var subscription = controller.onLists().listen(
      (list) => lists.add([for (var item in list) '$item']),
    );
    await pumpEventQueue();
    var id = await controller.addList('Other');
    await pumpEventQueue();
    var taskId = await controller.addTask(id, 'One');
    await pumpEventQueue();
    await controller.setTaskDone(taskId, true);
    await pumpEventQueue();
    await controller.deleteList(id);
    await pumpEventQueue();
    await subscription.cancel();

    expect(lists.map((list) => list.length), [2, 3, 3, 3, 2]);
    expect(lists[1][1], 'Other (0 tasks, 0 done)');
    expect(lists[2][1], 'Other (1 tasks, 0 done)');
    expect(lists[3][1], 'Other (1 tasks, 1 done)');
  });

  test('a change of this object is told, a refresh is not', () async {
    var told = 0;
    controller.onLocalChange = () => told++;
    var emitted = 0;
    var subscription = controller.onLists().listen((_) => emitted++);
    await pumpEventQueue();

    await controller.addList('Other');
    await pumpEventQueue();
    expect(told, 1);
    expect(emitted, 2);

    // Another tab changed the data.
    await controller.refresh();
    await pumpEventQueue();
    expect(told, 1);
    expect(emitted, 3);
    await subscription.cancel();
  });

  test('state for the scenario tool', () async {
    var state = await controller.state();
    expect(state['path'], 'memory');
    var lists = (state['lists'] as List).cast<Map>();
    expect(lists.map((list) => list['name']), ['Groceries', 'Work']);
    expect(lists.first['taskCount'], 3);
    expect(lists.first['doneCount'], 1);
    expect((lists.first['tasks'] as List).cast<Map>().first, {
      'id': 2,
      'title': 'Milk',
      'done': true,
    });
  });

  test('a held write', () async {
    expect(controller.writeHeld, isFalse);

    await controller.holdWrite();

    expect(controller.writeHeld, isTrue);
    // Not read again while held: the store may be locked.
    var emitted = 0;
    var subscription = controller.onLists().listen((_) => emitted++);
    await pumpEventQueue();
    await controller.refresh();
    await pumpEventQueue();
    expect(emitted, 1);
    await subscription.cancel();
  });
}
