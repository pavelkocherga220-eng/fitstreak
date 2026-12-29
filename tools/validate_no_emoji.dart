import 'dart:io';

/// Mirrors the emoji regex from `test/editorial_bento_and_smoke_test.dart`
/// to enforce zero system emojis in production UI code (`lib/` and Android Kotlin).
final RegExp kSystemEmojiRegex = RegExp(
  r'[\u2600-\u27BF\uFE0F\u200D\u23E9-\u23FA\u2B50\u2B55\u25AA-\u25FE'
  r'\u203C\u2049\u2139]|\uD83C[\uDC00-\uDFFF]|\uD83D[\uDC00-\uDFFF]'
  r'|\uD83E[\uDC00-\uDFFF]',
);

List<String> findEmojiViolations(Directory rootDir) {
  final hits = <String>[];
  if (!rootDir.existsSync()) return hits;

  final files = rootDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') || f.path.endsWith('.kt'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final trimmed = lines[i].trimLeft();
      if (trimmed.startsWith('//') ||
          trimmed.startsWith('///') ||
          trimmed.startsWith('*') ||
          trimmed.startsWith('/*')) {
        continue;
      }
      if (kSystemEmojiRegex.hasMatch(lines[i])) {
        hits.add('${file.path}:${i + 1}: $trimmed');
      }
    }
  }
  return hits;
}

void main(List<String> args) {
  final targets = args.isNotEmpty
      ? args
      : const ['lib', 'android/app/src/main/kotlin'];

  final hits = <String>[];
  for (final targetPath in targets) {
    final dir = Directory(targetPath);
    if (!dir.existsSync()) {
      stderr.writeln('Directory not found: $targetPath');
      exitCode = 2;
      return;
    }
    hits.addAll(findEmojiViolations(dir));
  }

  final label = targets.join(', ');
  if (hits.isNotEmpty) {
    stderr.writeln('ERROR: Found system emojis in $label:');
    for (final hit in hits) {
      stderr.writeln('  $hit');
    }
    exitCode = 1;
    return;
  }

  stdout.writeln('OK: No system emojis found in $label.');
}
