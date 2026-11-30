/// A todo list with the counts of its tasks.
class TodoList {
  /// Id.
  final int id;

  /// Name.
  final String name;

  /// Number of tasks.
  final int taskCount;

  /// Number of done tasks.
  final int doneCount;

  /// List [id] named [name].
  const TodoList({
    required this.id,
    required this.name,
    required this.taskCount,
    required this.doneCount,
  });

  /// For the scenario tool.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'taskCount': taskCount,
    'doneCount': doneCount,
  };

  @override
  String toString() => '$name ($taskCount tasks, $doneCount done)';
}

/// A task of a todo list.
class Task {
  /// Id.
  final int id;

  /// Todo list id.
  final int listId;

  /// Title.
  final String title;

  /// Done.
  final bool done;

  /// Task [id] of the list [listId].
  const Task({
    required this.id,
    required this.listId,
    required this.title,
    required this.done,
  });

  /// For the scenario tool.
  Map<String, Object?> toJson() => {'id': id, 'title': title, 'done': done};

  @override
  String toString() => '$title${done ? ' (done)' : ''}';
}
