/// The tests of a `TodoStore` implementation
/// (`tekartik_flutter_todo_scenario_app`): what the todo scenario app
/// expects from a store, checked without the app.
library;

import 'package:tekartik_flutter_todo_scenario_app/todo_store.dart';
import 'package:test/test.dart';

/// Declares the tests of the stores made by [createStore].
///
/// [createStore] returns a store on the same location each time: a store
/// sees the data of a previous one once that one is closed. The location is
/// deleted before each test.
void todoStoreTests(TodoStore Function() createStore) {
  group('todo store', () {
    late TodoStore store;

    setUp(() async {
      store = createStore();
      await store.delete();
    });
    tearDown(() async {
      await store.close();
    });

    test('created once', () async {
      expect(store.isOpen, isFalse);
      expect(await store.open(), isTrue);
      expect(store.isOpen, isTrue);
      expect(store.path, isNotEmpty);
      expect(await store.getLists(), isEmpty);
      await store.close();
      expect(store.isOpen, isFalse);

      expect(await store.open(), isFalse);
    });

    test('lists sorted by name, with their counts', () async {
      await store.open();
      var work = await store.addList('Work');
      var groceries = await store.addList('Groceries');
      expect(work, isNot(groceries));
      var milk = await store.addTask(groceries, 'Milk');
      await store.addTask(groceries, 'Bread');
      await store.addTask(work, 'Review');
      await store.setTaskDone(milk, true);

      expect((await store.getLists()).map((list) => '$list'), [
        'Groceries (2 tasks, 1 done)',
        'Work (1 tasks, 0 done)',
      ]);
      // Nothing changed elsewhere: a reload keeps what was written.
      await store.reload();
      var list = (await store.getList(groceries))!;
      expect(list.id, groceries);
      expect('$list', 'Groceries (2 tasks, 1 done)');
      expect(await store.getList(groceries + work + 1000), isNull);
    });

    test('tasks in the order added, done and deleted', () async {
      await store.open();
      var list = await store.addList('List');
      var other = await store.addList('Other');
      var first = await store.addTask(list, 'First');
      await store.addTask(other, 'Elsewhere');
      var second = await store.addTask(list, 'Second');

      var tasks = await store.getTasks(list);
      expect(tasks.map((task) => task.id), [first, second]);
      expect(tasks.map((task) => task.listId).toSet(), {list});
      expect(tasks.map((task) => '$task'), ['First', 'Second']);

      await store.setTaskDone(second, true);
      expect((await store.getTasks(list)).map((task) => '$task'), [
        'First',
        'Second (done)',
      ]);
      await store.setTaskDone(second, false);
      await store.deleteTask(first);
      expect((await store.getTasks(list)).map((task) => '$task'), ['Second']);
      expect('${await store.getList(list)}', 'List (1 tasks, 0 done)');
    });

    test('deleting a list deletes its tasks only', () async {
      await store.open();
      var list = await store.addList('List');
      var other = await store.addList('Other');
      await store.addTask(list, 'One');
      await store.addTask(list, 'Two');
      await store.addTask(other, 'Kept');

      await store.deleteList(list);

      expect((await store.getLists()).map((list) => '$list'), [
        'Other (1 tasks, 0 done)',
      ]);
      expect(await store.getList(list), isNull);
      expect(await store.getTasks(list), isEmpty);
      expect((await store.getTasks(other)).map((task) => '$task'), ['Kept']);
    });

    test('data kept by a close, gone after a delete', () async {
      await store.open();
      await todoStoreAddDemoData(store);
      await store.close();

      var again = createStore();
      expect(await again.open(), isFalse);
      expect((await again.getLists()).map((list) => '$list'), [
        'Groceries (3 tasks, 1 done)',
        'Work (1 tasks, 1 done)',
      ]);
      // Ids are not reused.
      var listIds = (await again.getLists()).map((list) => list.id).toSet();
      expect(listIds.contains(await again.addList('New')), isFalse);

      await again.delete();
      expect(again.isOpen, isFalse);
      expect(await again.open(), isTrue);
      expect(await again.getLists(), isEmpty);
      await again.close();
    });
  });
}
