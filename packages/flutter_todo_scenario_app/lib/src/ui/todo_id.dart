import 'package:material_ui/material_ui.dart';

import '../todo_ids.dart';

export '../todo_ids.dart';

/// Identifies [child] with [id] for the scenario tool, see [TodoIds].
class TodoId extends StatelessWidget {
  /// Id.
  final String id;

  /// Identified widget.
  final Widget child;

  /// Identifies [child] with [id].
  TodoId(this.id, {required this.child}) : super(key: ValueKey(id));

  @override
  Widget build(BuildContext context) => Semantics(identifier: id, child: child);
}
