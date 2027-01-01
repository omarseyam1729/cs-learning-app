import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// How well one question is known. Boxes are days until the next review.
class Recall {
  Recall({this.box = 0, this.right = 0, this.wrong = 0, required this.due});

  factory Recall.fromJson(Map<String, Object?> j) => Recall(
    box: j['box'] as int? ?? 0,
    right: j['right'] as int? ?? 0,
    wrong: j['wrong'] as int? ?? 0,
    due: DateTime.tryParse(j['due'] as String? ?? '') ?? DateTime(2000),
  );

  static const days = [1, 2, 4, 9, 21, 45, 90];
  final int box, right, wrong;
  final DateTime due;

  Map<String, Object?> toJson() => {'box': box, 'right': right, 'wrong': wrong, 'due': due.toIso8601String()};
}

/// What has been read and answered. Keyed by id, so lessons can be reworded
/// without losing history.
class Progress extends ChangeNotifier {
  Progress(this._file);

  final File _file;
  final Map<String, DateTime> _read = {};
  final Map<String, Recall> _recall = {};
  final Map<String, int> _places = {};
  String? lastLesson;
  Future<void> _saving = Future.value();

  Future<void> load() async {
    if (!await _file.exists()) return;
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, Object?>;
      for (final e in (j['read'] as Map<String, Object?>? ?? {}).entries) {
        _read[e.key] = DateTime.parse(e.value as String);
      }
      for (final e in (j['questions'] as Map<String, Object?>? ?? {}).entries) {
        _recall[e.key] = Recall.fromJson(e.value as Map<String, Object?>);
      }
      for (final e in (j['places'] as Map<String, Object?>? ?? {}).entries) {
        _places[e.key] = e.value as int;
      }
      lastLesson = j['lastLesson'] as String?;
    } on Object {
      // Keep the damaged file for inspection instead of overwriting it.
      await _file.rename('${_file.path}.damaged');
      _read.clear();
      _recall.clear();
      _places.clear();
    }
    notifyListeners();
  }

  bool isRead(String lesson) => _read.containsKey(lesson);
  Recall? recall(String question) => _recall[question];

  /// The card a half-read lesson was left at.
  int place(String lesson) => _places[lesson] ?? 0;

  void open(String lesson, {int card = 0}) {
    if (lastLesson == lesson && place(lesson) == card) return;
    lastLesson = lesson;
    _places[lesson] = card;
    _save();
  }

  void markRead(String lesson) {
    _places.remove(lesson);
    _read[lesson] = DateTime.now();
    _save();
  }

  void answered(String question, {required bool right, DateTime? now}) {
    final old = _recall[question];
    final box = right ? ((old?.box ?? -1) + 1).clamp(0, Recall.days.length - 1) : 0;
    _recall[question] = Recall(
      box: box,
      right: (old?.right ?? 0) + (right ? 1 : 0),
      wrong: (old?.wrong ?? 0) + (right ? 0 : 1),
      due: (now ?? DateTime.now()).add(Duration(days: Recall.days[box])),
    );
    _save();
  }

  /// Completes when everything so far is on disk.
  Future<void> get saved => _saving;

  void _save() {
    notifyListeners();
    final text = jsonEncode({
      'formatVersion': 1,
      'lastLesson': lastLesson,
      'places': _places,
      'read': {for (final e in _read.entries) e.key: e.value.toIso8601String()},
      'questions': {for (final e in _recall.entries) e.key: e.value.toJson()},
    });
    // Write a new file, flush it, then rename it over the old one, so that a
    // crash leaves all of the old or all of the new. OS guide, level 8.
    _saving = _saving.then((_) async {
      try {
        final temp = File('${_file.path}.new');
        await temp.writeAsString(text, flush: true);
        await temp.rename(_file.path);
      } on FileSystemException catch (e, stack) {
        // Every save writes everything, so the next one makes up for this.
        FlutterError.reportError(FlutterErrorDetails(exception: e, stack: stack, library: 'progress'));
      }
    });
  }
}
