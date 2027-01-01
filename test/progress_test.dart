import 'dart:io';

import 'package:cs_learning/progress/progress.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File file;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('progress');
    file = File('${dir.path}/progress.json');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('survives a restart', () async {
    final a = Progress(file)
      ..open('os.scheduler')
      ..markRead('os.scheduler')
      ..answered('q1', right: true)
      ..answered('q2', right: false)
      ..open('os.locks', card: 3);
    await a.saved;
    final b = Progress(file);
    await b.load();
    expect(b.lastLesson, 'os.locks');
    expect(b.place('os.locks'), 3);
    expect(b.place('os.scheduler'), 0, reason: 'finished, so it starts over');
    expect(b.isRead('os.scheduler'), isTrue);
    expect(b.recall('q1')!.right, 1);
    expect(b.recall('q2')!.wrong, 1);
    expect(File('${file.path}.new').existsSync(), isFalse);
  });

  test('right answers wait longer each time, a wrong one starts over', () async {
    final p = Progress(file);
    final now = DateTime(2027, 1, 1);
    int days() => p.recall('q')!.due.difference(now).inDays;
    final seen = <int>[];
    for (final right in [true, true, true, false, true]) {
      p.answered('q', right: right, now: now);
      seen.add(days());
    }
    expect(seen, [1, 2, 4, 1, 2]);
    await p.saved;
  });

  test('a save that fails does not stop the next one', () async {
    final old = FlutterError.onError;
    final reported = <Object>[];
    FlutterError.onError = (d) => reported.add(d.exception);
    addTearDown(() => FlutterError.onError = old);

    final gone = Directory('${dir.path}/gone');
    final p = Progress(File('${gone.path}/progress.json'))..markRead('a');
    await p.saved;
    expect(reported.single, isA<FileSystemException>());
    gone.createSync();
    p.markRead('b');
    await p.saved;
    final again = Progress(File('${gone.path}/progress.json'));
    await again.load();
    expect([again.isRead('a'), again.isRead('b')], [true, true]);
  });

  test('a damaged file is set aside, not overwritten', () async {
    file.writeAsStringSync('{"read": ');
    final p = Progress(file);
    await p.load();
    expect(p.isRead('x'), isFalse);
    expect(File('${file.path}.damaged').readAsStringSync(), '{"read": ');
  });
}
