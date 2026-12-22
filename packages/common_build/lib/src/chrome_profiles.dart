import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart';

/// The names of the temporary profiles start with one of these.
const chromeProfilePrefixes = ['cdp_chrome_', 'cdp_screenshot_'];

/// In a profile, the file its tool locks as long as it runs, named after its
/// pid (`cdp_tool_1234.lock`): a lock ends with its process, however it ends.
const _lockPrefix = 'cdp_tool_';

/// Marks [profile] as used by this process until the file is closed.
Future<RandomAccessFile> lockChromeProfile(Directory profile) async {
  var file = await File(
    join(profile.path, '$_lockPrefix$pid.lock'),
  ).open(mode: FileMode.write);
  try {
    await file.lock();
  } on FileSystemException {
    // No locks there: its age will tell.
  }
  return file;
}

/// Deletes the profiles of [temp] (the temporary folder of the system) left
/// by the tools that did not close their Chrome, about 50 MB each: killed, or
/// stopped without `closeChromeOnSignal`. The Chrome of one that still runs
/// is closed first. Returns the folders deleted.
///
/// A profile without a lock file (an older version) is one a day after its
/// start, and only when its Chrome does not run.
Future<List<String>> deleteLeftoverChromeProfiles({Directory? temp}) async {
  temp ??= Directory.systemTemp;
  var deleted = <String>[];
  try {
    await for (var entity in temp.list(followLinks: false)) {
      if (entity is Directory &&
          chromeProfilePrefixes.any(basename(entity.path).startsWith)) {
        try {
          if (await _isLeftover(entity)) {
            await entity.delete(recursive: true);
            deleted.add(entity.path);
          }
        } catch (_) {
          // Someone else's, or just gone.
        }
      }
    }
  } on FileSystemException {
    // Not readable: nothing to clean.
  }
  return deleted;
}

Future<bool> _isLeftover(Directory profile) async {
  var age = DateTime.now().difference(profile.statSync().modified);
  var locks = await profile
      .list(followLinks: false)
      .where((entity) => basename(entity.path).startsWith(_lockPrefix))
      .toList();
  if (locks.isEmpty) {
    return age > const Duration(days: 1) &&
        await _connect(profile, (_) async {}) == null;
  }
  if (age < const Duration(minutes: 1)) {
    // Maybe created right now, its file not locked yet.
    return false;
  }
  for (var lock in locks) {
    // Ours: never opened, closing it would end the lock of another isolate.
    if (basename(lock.path) == '$_lockPrefix$pid.lock' ||
        !await _isFree(File(lock.path))) {
      return false;
    }
  }
  // Nobody drives its Chrome any more.
  await _connect(profile, (browser) async {
    browser.add(jsonEncode({'id': 1, 'method': 'Browser.close'}));
    await browser.drain<void>().timeout(const Duration(seconds: 5));
    // Its last files.
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });
  return true;
}

Future<bool> _isFree(File file) async {
  // Appending keeps what is there.
  var opened = await file.open(mode: FileMode.append);
  try {
    await opened.lock();
    return true;
  } on FileSystemException {
    return false;
  } finally {
    await opened.close();
  }
}

/// Calls [action] with the DevTools of the Chrome that runs in [profile], null
/// when none does: the id in its address is its own, another Chrome on the
/// same port refuses it.
Future<bool?> _connect(
  Directory profile,
  Future<void> Function(WebSocket browser) action,
) async {
  var file = File(join(profile.path, 'DevToolsActivePort'));
  if (!file.existsSync()) {
    return null;
  }
  var [port, path, ...] = [...await file.readAsLines(), '', ''];
  WebSocket browser;
  try {
    browser = await WebSocket.connect(
      'ws://127.0.0.1:$port$path',
    ).timeout(const Duration(seconds: 3));
  } catch (_) {
    return null;
  }
  try {
    await action(browser);
  } catch (_) {
    // As closed as it gets.
  } finally {
    unawaited(browser.close());
  }
  return true;
}
