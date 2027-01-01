// Checks content packs with the app's own parser.
//
//   dart run tool/validate_content.dart            every pack in content/
//   dart run tool/validate_content.dart my_pack/   one pack
import 'dart:io';

import 'package:cs_learning/content/parser.dart';
import 'package:cs_learning/sims/checks.dart';

Future<void> main(List<String> args) async {
  final dirs =
      args.isNotEmpty
            ? [for (final a in args) Directory(a)]
            : Directory('content').listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  var failed = false;
  for (final dir in dirs) {
    final result = await PackParser((path) async {
      final f = File('${dir.path}/$path');
      return f.existsSync() ? f.readAsString() : null;
    }, simChecks).parse();
    for (final e in result.issues.errors) {
      stdout.writeln('  ERROR   $e');
    }
    for (final w in result.issues.warnings) {
      stdout.writeln('  warning $w');
    }
    final p = result.pack;
    stdout.writeln(
      result.ok
          ? 'OK      ${dir.path}: ${p!.lessons.length} lessons with ${p.lessons.fold(0, (s, l) => s + l.cards.length)} cards, '
                '${p.questions.length} questions, ${p.contents.length - p.lessons.length} lessons planned'
          : 'FAILED  ${dir.path}: ${result.issues.errors.length} errors',
    );
    failed |= !result.ok;
  }
  if (failed) exitCode = 1;
}
