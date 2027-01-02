import 'dart:io';

/// Safely removes a temporary Hive directory in test teardowns.
///
/// On Windows, fire-and-forget async `ReviewService` prefs opens can hold a
/// transient file handle (`FileSystemException` / `PathAccessException`,
/// OS error 32) immediately after `Hive.close()`. Ignoring that transient
/// error keeps test teardowns deterministic without hiding test failures.
Future<void> safeDeleteTempDir(Directory dir) async {
  if (!dir.existsSync()) return;
  try {
    await dir.delete(recursive: true);
  } on FileSystemException {
    // Ignore transient Windows file handle from background prefs open.
  }
}
