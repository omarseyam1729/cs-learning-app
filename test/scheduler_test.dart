import 'package:cs_learning/player/timeline.dart';
import 'package:cs_learning/sims/scheduler/model.dart';
import 'package:flutter_test/flutter_test.dart';

SchedState runFor(SchedulerModel m, int ms) {
  var s = m.initial;
  while (s.time < ms) {
    s = m.auto(s);
  }
  return s;
}

void main() {
  // Shares measured on Linux for the guide, level 5.
  for (final (nice, percent) in [(0, 50), (5, 25), (10, 10)]) {
    test('nice 0 against nice $nice leaves $percent%', () {
      final s = runFor(
        SchedulerModel(
          specs: [
            const TaskSpec('A'),
            TaskSpec('B', nice: nice),
          ],
        ),
        4000,
      );
      expect(s.share(1) * 100, closeTo(percent, 1.5));
    });
  }

  test('equal tasks alternate in whole slices', () {
    final s = runFor(SchedulerModel(specs: const [TaskSpec('A'), TaskSpec('B')]), 16);
    expect(s.history.map((h) => h[0]).join(), '0000111100001111');
  });

  test('a sleeper cuts in front of four busy loops', () {
    final m = SchedulerModel(
      specs: const [TaskSpec('A'), TaskSpec('B'), TaskSpec('C'), TaskSpec('D'), TaskSpec('E', runMs: 1, sleepMs: 5)],
    );
    var s = m.initial;
    final waits = <int>[];
    for (var i = 0; i < 2000; i++) {
      final next = m.auto(s);
      final e = next.tasks[4], was = s.tasks[4];
      if (was.state == RunState.blocked && e.state != RunState.blocked) {
        var n = next, wait = 0;
        while (n.tasks[4].state == RunState.ready) {
          n = m.auto(n);
          wait++;
        }
        waits.add(wait);
      }
      s = next;
    }
    waits.sort();
    expect(waits.length, greaterThan(100));
    expect(waits[waits.length ~/ 2], 0, reason: 'typically at once');
    expect(waits.last, lessThanOrEqualTo(4), reason: 'never worse than a slice');
  });

  test('without the timer a busy loop never lets go', () {
    final s = runFor(SchedulerModel(specs: const [TaskSpec('A'), TaskSpec('B')], timer: false), 500);
    expect(s.tasks[1].cpuMs, 0);
  });

  test('a 20% limit runs 20 ms and freezes for 80', () {
    final m = SchedulerModel(specs: const [TaskSpec('A', quotaMs: 20)]);
    final ran = <bool>[];
    var s = m.initial;
    for (var i = 0; i < 300; i++) {
      ran.add(s.tasks[0].state == RunState.running);
      s = m.auto(s);
    }
    for (var i = 0; i < 300; i++) {
      expect(ran[i], i % 100 < 20, reason: 'at $i ms');
    }
  });

  test('two cores run two tasks at once', () {
    final s = runFor(SchedulerModel(specs: const [TaskSpec('A'), TaskSpec('B')], cores: 2), 50);
    expect([for (final t in s.tasks) t.cpuMs], [50, 50]);
  });

  test('replay: the same steps give the same timeline, and acting drops the old future', () {
    Timeline<SchedState, SchedAction> play() {
      final t = Timeline(SchedulerModel(specs: const [TaskSpec('A'), TaskSpec('B', runMs: 2, sleepMs: 3)]));
      for (var i = 0; i < 40; i++) {
        t.forward();
      }
      t.act(SetNice(0, 10));
      for (var i = 0; i < 40; i++) {
        t.forward();
      }
      return t;
    }

    String show(SchedState s) => '${s.time} ${s.tasks.map((t) => '${t.state.name}${t.cpuMs}/${t.vruntime}')} ${s.note}';
    final a = play(), b = play();
    final before = [for (var i = 0; i < a.length; i++) show(a[i])];
    expect(before, [for (var i = 0; i < b.length; i++) show(b[i])]);

    a.seek(5);
    a.seek(a.length - 1);
    expect([for (var i = 0; i < a.length; i++) show(a[i])], before, reason: 'scrubbing changes nothing');

    a.seek(10);
    a.act(SetTimer(false));
    expect(a.length, 12);
    expect(a.atEnd, isTrue);
  });
}
