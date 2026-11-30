/// Changes shared between the tabs of the web app: a tab tells the
/// others after a write (`todoNotifyOtherTabs`), they read again
/// (`todoOnOtherTabChange`). Nothing off the web.
library;

export 'todo_tab_changes_stub.dart'
    if (dart.library.js_interop) 'todo_tab_changes_web.dart';
