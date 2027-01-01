// Runs every thread lab in the content packs through all orderings and prints
// the endings, so the text beside each one can be checked against the facts.
//
//   dart run tool/explore_labs.dart            every pack
//   dart run tool/explore_labs.dart threads    one pack
import 'dart:convert';
import 'dart:io';

import 'package:cs_learning/content/node.dart';
import 'package:cs_learning/sims/threads/model.dart';

void main(List<String> args) {
  final roots = args.isEmpty ? [Directory('content')] : [for (final a in args) Directory('content/$a')];
  final files = [
    for (final d in roots)
      for (final f in d.listSync(recursive: true).whereType<File>())
        if (f.path.contains('/lessons/') && f.path.endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    final lesson = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    for (final (i, card) in (lesson['cards'] as List).indexed) {
      for (final block in (card as Map)['blocks'] as List) {
        if (block case {'sim': 'threads', 'config': final Map<String, dynamic> config}) {
          final e = ThreadLabModel.fromConfig(Node(config, f.path, Issues())).explore();
          stdout.writeln('${lesson['id']} card ${i + 1} "${card['title'] ?? ''}"${e.complete ? '' : '  GAVE UP'}');
          for (final x in e.endings) {
            stdout.writeln('   ${x.good ? 'ok  ' : 'BAD '} ${x.label}');
          }
        }
      }
    }
  }
}
