import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../sims/checks.dart';
import 'models.dart';
import 'node.dart';
import 'parser.dart';

/// Every pack the app can show, and what was wrong with the others.
class Library {
  Library(this.packs, this.problems);
  final List<Pack> packs;
  final List<ContentError> problems;

  static Future<Library> load(AssetBundle bundle) async {
    final packs = <Pack>[];
    final problems = <ContentError>[];
    final list = jsonDecode(await bundle.loadString('content/packs.json')) as Map<String, Object?>;
    for (final name in (list['packs']! as List).cast<String>()) {
      final result = await PackParser((path) async {
        try {
          return await bundle.loadString('content/$name/$path', cache: false);
        } on FlutterError {
          return null;
        }
      }, simChecks).parse();
      if (result.pack != null) packs.add(result.pack!);
      problems.addAll([for (final e in result.issues.errors) ContentError('$name/${e.where}', e.message)]);
    }
    return Library(packs, problems);
  }

  (Pack, Lesson)? find(String? lessonId) {
    for (final p in packs) {
      for (final l in p.lessons) {
        if (l.id == lessonId) return (p, l);
      }
    }
    return null;
  }
}
