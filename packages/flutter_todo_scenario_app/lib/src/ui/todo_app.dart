import 'package:material_ui/material_ui.dart';

import '../app/todo_setup.dart';
import '../todo_controller.dart';
import '../todo_model.dart';
import 'todo_dialogs.dart';
import 'todo_id.dart';

/// The todo app: todo lists and their tasks.
class TodoApp extends StatelessWidget {
  /// Variant setup.
  final TodoAppSetup setup;

  /// The data, its store open.
  final TodoController controller;

  /// App on [controller].
  const TodoApp({super.key, required this.setup, required this.controller});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Todo ${setup.variant}',
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: TodoListsPage(setup: setup, controller: controller),
    );
  }
}

/// Todo lists page.
class TodoListsPage extends StatefulWidget {
  /// Variant setup.
  final TodoAppSetup setup;

  /// The data, its store open.
  final TodoController controller;

  /// Lists of [controller].
  const TodoListsPage({
    super.key,
    required this.setup,
    required this.controller,
  });

  @override
  State<TodoListsPage> createState() => _TodoListsPageState();
}

class _TodoListsPageState extends State<TodoListsPage> {
  TodoController get controller => widget.controller;
  late final _lists = controller.onLists();

  Future<void> _addList() async {
    var name = await showTodoNameDialog(
      context,
      title: 'New list',
      label: 'Name',
    );
    if (name != null) {
      await controller.addList(name);
    }
  }

  Future<void> _onMenu(String value) async {
    switch (value) {
      case TodoIds.menuReset:
        await controller.reset();
      case TodoIds.menuHoldWrite:
        await controller.holdWrite();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    var theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('Todo · ${widget.setup.variant}'),
        actions: [
          TodoId(
            TodoIds.menu,
            child: PopupMenuButton<String>(
              onSelected: _onMenu,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: TodoIds.menuReset,
                  child: TodoId(
                    TodoIds.menuReset,
                    child: const Text('Reset demo data'),
                  ),
                ),
                PopupMenuItem(
                  value: TodoIds.menuHoldWrite,
                  child: TodoId(
                    TodoIds.menuHoldWrite,
                    child: const Text('Hold a write'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              '${widget.setup.implementation}\n${controller.store.path}',
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (controller.writeHeld)
            TodoId(
              TodoIds.heldBanner,
              child: Container(
                color: theme.colorScheme.errorContainer,
                padding: const EdgeInsets.all(16),
                child: const Text(
                  'A write is held, it never completes and the store may be '
                  'locked: hot restart or restart the app.',
                ),
              ),
            ),
          Expanded(
            child: StreamBuilder<List<TodoList>>(
              stream: _lists,
              builder: (context, snapshot) {
                var lists = snapshot.data;
                if (lists == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                return ListView(
                  children: [
                    for (var list in lists)
                      TodoId(
                        TodoIds.list(list.id),
                        child: ListTile(
                          title: Text(list.name),
                          subtitle: Text(
                            '${list.taskCount} tasks, ${list.doneCount} done',
                          ),
                          onTap: () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => TodoTasksPage(
                                controller: controller,
                                listId: list.id,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: TodoId(
        TodoIds.addList,
        child: FloatingActionButton(
          onPressed: _addList,
          tooltip: 'New list',
          child: const Icon(Icons.playlist_add),
        ),
      ),
    );
  }
}

/// Tasks of a todo list.
class TodoTasksPage extends StatefulWidget {
  /// The data, its store open.
  final TodoController controller;

  /// Todo list id.
  final int listId;

  /// Tasks of [listId].
  const TodoTasksPage({
    super.key,
    required this.controller,
    required this.listId,
  });

  @override
  State<TodoTasksPage> createState() => _TodoTasksPageState();
}

class _TodoTasksPageState extends State<TodoTasksPage> {
  TodoController get controller => widget.controller;
  int get listId => widget.listId;
  late final _list = controller.onList(listId);
  late final _tasks = controller.onTasks(listId);

  Future<void> _addTask(BuildContext context) async {
    var title = await showTodoNameDialog(
      context,
      title: 'New task',
      label: 'Title',
    );
    if (title != null) {
      await controller.addTask(listId, title);
    }
  }

  Future<void> _deleteList(BuildContext context, TodoList list) async {
    if (await showTodoConfirmDialog(
      context,
      title: 'Delete ${list.name}?',
      content: 'Its ${list.taskCount} tasks are deleted too.',
    )) {
      await controller.deleteList(listId);
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TodoList?>(
      stream: _list,
      builder: (context, snapshot) {
        var list = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            leading: TodoId(TodoIds.back, child: const BackButton()),
            title: Text(list?.name ?? ''),
            actions: [
              if (list != null)
                TodoId(
                  TodoIds.deleteList,
                  child: IconButton(
                    tooltip: 'Delete list',
                    icon: const Icon(Icons.delete),
                    onPressed: () => _deleteList(context, list),
                  ),
                ),
            ],
          ),
          body: StreamBuilder<List<Task>>(
            stream: _tasks,
            builder: (context, snapshot) {
              var tasks = snapshot.data;
              if (tasks == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return ListView(
                children: [
                  for (var task in tasks)
                    ListTile(
                      leading: TodoId(
                        TodoIds.taskDone(task.id),
                        child: Checkbox(
                          value: task.done,
                          onChanged: (done) =>
                              controller.setTaskDone(task.id, done ?? false),
                        ),
                      ),
                      title: Text(
                        task.title,
                        style: task.done
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      trailing: TodoId(
                        TodoIds.taskDelete(task.id),
                        child: IconButton(
                          tooltip: 'Delete task',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => controller.deleteTask(task.id),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          floatingActionButton: TodoId(
            TodoIds.addTask,
            child: FloatingActionButton(
              onPressed: () => _addTask(context),
              tooltip: 'New task',
              child: const Icon(Icons.add),
            ),
          ),
        );
      },
    );
  }
}
