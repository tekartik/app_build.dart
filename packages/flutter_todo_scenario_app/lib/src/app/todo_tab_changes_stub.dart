/// Tells the other tabs of the web app that the data changed: nothing
/// off the web.
void todoNotifyOtherTabs() {}

/// Emits when another tab of the web app changed the data: never off the
/// web.
Stream<void> get todoOnOtherTabChange => const Stream<void>.empty();
