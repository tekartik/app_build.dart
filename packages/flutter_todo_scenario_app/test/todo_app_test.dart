import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tekartik_flutter_todo_scenario_app/todo_app.dart';

void main() {
  testWidgets('lists, tasks and ids', (tester) async {
    var store = TodoStoreMemory();
    var controller = TodoController(store);
    await controller.open();
    var setup = TodoAppSetup(
      variant: 'test',
      implementation: 'memory',
      store: store,
    );
    await tester.pumpWidget(TodoApp(setup: setup, controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('3 tasks, 1 done'), findsOneWidget);
    expect(find.text('memory\nmemory'), findsOneWidget);

    // Ids are keys and semantics identifiers.
    var groceries = (await store.getLists()).first;
    var listFinder = find.byKey(ValueKey(TodoIds.list(groceries.id)));
    expect(listFinder, findsOneWidget);
    expect(
      tester.getSemantics(listFinder).identifier,
      TodoIds.list(groceries.id),
    );

    await tester.tap(listFinder);
    await tester.pumpAndSettle();
    expect(find.text('Coffee'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey(TodoIds.addTask)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Tea');
    await tester.tap(find.byKey(const ValueKey(TodoIds.dialogOk)));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect((await store.getList(groceries.id))!.taskCount, 4);

    // Back to the lists, updated; then a held write shows its banner.
    await tester.tap(find.byKey(const ValueKey(TodoIds.back)));
    await tester.pumpAndSettle();
    expect(find.text('4 tasks, 1 done'), findsOneWidget);
    expect(find.byKey(const ValueKey(TodoIds.heldBanner)), findsNothing);
    await tester.tap(find.byKey(const ValueKey(TodoIds.menu)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey(TodoIds.menuHoldWrite)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(TodoIds.heldBanner)), findsOneWidget);
  });
}
