import 'dart:math';

import '../../content/node.dart';
import '../../player/timeline.dart';

/// A simplified version of Linux's EEVDF scheduler, in steps of 1 ms.
///
/// Kept: weights from nice values, "only those owed time may run", "earliest
/// deadline first", preemption when a sleeper wakes, CPU limits per period.
/// Left out: scheduling classes, moving tasks between cores by load, slices
/// shorter than a step.
enum RunState { running, ready, blocked, frozen }

class TaskSpec {
  const TaskSpec(this.name, {this.nice = 0, this.runMs, this.sleepMs = 0, this.quotaMs, this.periodMs = 100});
  final String name;
  final int nice;

  /// Runs this long, then sleeps [sleepMs]. Null is an endless loop.
  final int? runMs;
  final int sleepMs;

  /// At most this much CPU in every [periodMs].
  final int? quotaMs;
  final int periodMs;
}

class Task {
  const Task({
    required this.spec,
    required this.nice,
    required this.state,
    this.core,
    this.vruntime = 0,
    this.deadline = 0,
    this.left = 0,
    this.cpuMs = 0,
    this.usedInPeriod = 0,
    this.readySince = 0,
    this.worstWait = 0,
  });

  final TaskSpec spec;
  final int nice;
  final RunState state;
  final int? core;

  /// CPU time scaled by weight: a heavy task's clock runs slowly.
  final double vruntime, deadline;

  /// ms left of the current burst or sleep. Unused for endless loops.
  final int left;
  final int cpuMs, usedInPeriod, readySince, worstWait;

  String get name => spec.name;
  bool get runnable => state == RunState.running || state == RunState.ready;

  Task copy({
    int? nice,
    RunState? state,
    int? Function()? core,
    double? vruntime,
    double? deadline,
    int? left,
    int? cpuMs,
    int? usedInPeriod,
    int? readySince,
    int? worstWait,
  }) => Task(
    spec: spec,
    nice: nice ?? this.nice,
    state: state ?? this.state,
    core: core == null ? this.core : core(),
    vruntime: vruntime ?? this.vruntime,
    deadline: deadline ?? this.deadline,
    left: left ?? this.left,
    cpuMs: cpuMs ?? this.cpuMs,
    usedInPeriod: usedInPeriod ?? this.usedInPeriod,
    readySince: readySince ?? this.readySince,
    worstWait: worstWait ?? this.worstWait,
  );
}

class SchedState {
  const SchedState(this.time, this.tasks, this.timer, this.history, this.note);
  final int time;
  final List<Task> tasks;

  /// The hardware clock that gives the kernel the CPU back.
  final bool timer;

  /// Who ran on each core in each of the last ms, newest last. -1 is idle.
  final List<List<int>> history;
  final String note;

  /// Share of all CPU time handed out so far, from 0 to 1.
  double share(int i) {
    final total = tasks.fold(0, (s, t) => s + t.cpuMs);
    return total == 0 ? 0 : tasks[i].cpuMs / total;
  }
}

sealed class SchedAction {}

class SetNice extends SchedAction {
  SetNice(this.task, this.nice);
  final int task, nice;
}

class AddTask extends SchedAction {
  AddTask({required this.sleeper});
  final bool sleeper;
}

class SetTimer extends SchedAction {
  SetTimer(this.on);
  final bool on;
}

class SchedulerModel extends SimModel<SchedState, SchedAction> {
  SchedulerModel({
    required this.specs,
    this.cores = 1,
    this.sliceMs = 4,
    this.timer = true,
    this.show = allParts,
    this.controls = const {},
  });

  static const allParts = {'states', 'history', 'shares'};
  static const allControls = {'nice', 'add', 'timer'};

  factory SchedulerModel.fromConfig(Node c) {
    final cores = c.integer('cores', or: 1);
    if (cores < 1 || cores > 2) c.fail('cores', 'should be 1 or 2');
    final slice = c.integer('sliceMs', or: 4);
    if (slice < 1) c.fail('sliceMs', 'should be at least 1');
    final specs = <TaskSpec>[];
    for (final t in c.children('tasks')) {
      final nice = t.integer('nice', or: 0);
      if (nice < -20 || nice > 19) t.fail('nice', 'should be from -20 to 19');
      int? positive(String key) {
        if (t.raw(key) == null) return null;
        final v = t.integer(key);
        return v > 0 ? v : t.fail(key, 'should be above 0');
      }

      final run = positive('runMs');
      final sleep = positive('sleepMs');
      if ((run == null) != (sleep == null)) t.fail('runMs', 'and "sleepMs" go together');
      specs.add(
        TaskSpec(
          t.str('name'),
          nice: nice,
          runMs: run,
          sleepMs: sleep ?? 0,
          quotaMs: positive('quotaMs'),
          periodMs: positive('periodMs') ?? 100,
        ),
      );
      t.done();
    }
    if (specs.isEmpty || specs.length > maxTasks) c.fail('tasks', 'should hold 1 to $maxTasks tasks');
    Set<String> some(String key, Set<String> all, Set<String> or) {
      if (!c.has(key)) return or;
      final out = c.strings(key).toSet();
      for (final v in out) {
        if (!all.contains(v)) c.fail(key, '"$v" is not one of: ${all.join(', ')}');
      }
      return out;
    }

    return SchedulerModel(
      specs: specs,
      cores: cores,
      sliceMs: slice,
      timer: c.flag('timer', or: true),
      show: some('show', allParts, allParts),
      controls: some('controls', allControls, const {}),
    );
  }

  static const maxTasks = 6;
  static const historyMs = 60;

  final List<TaskSpec> specs;
  final int cores, sliceMs;
  final bool timer;

  /// Which parts of the drawing and which controls a card needs.
  final Set<String> show, controls;

  /// Linux's table, nice -20 to 19. Each step is worth about 25%.
  static const weights = [
    88761, 71755, 56483, 46273, 36291, 29154, 23254, 18705, 14949, 11916, //
    9548, 7620, 6100, 4904, 3906, 3121, 2501, 1991, 1586, 1277, //
    1024, 820, 655, 526, 423, 335, 272, 215, 172, 137, //
    110, 87, 70, 56, 45, 36, 29, 23, 18, 15,
  ];
  static int weight(int nice) => weights[nice + 20];

  /// How far a task's own clock moves in [ms] of real CPU time.
  static double _scaled(num ms, int nice) => ms * 1024 / weight(nice);

  @override
  late final SchedState initial = _fill(
    SchedState(0, [for (final s in specs) _fresh(s, 0, 0)], timer, const [], ''),
    [],
  );

  Task _fresh(TaskSpec s, double at, int now) => Task(
    spec: s,
    nice: s.nice,
    state: RunState.ready,
    vruntime: at,
    deadline: at + _scaled(sliceMs, s.nice),
    left: s.runMs ?? 0,
    readySince: now,
  );

  /// The fair share so far: the weighted average of all runnable clocks.
  static double _average(List<Task> tasks) {
    var sum = 0.0, total = 0.0;
    for (final t in tasks) {
      if (!t.runnable) continue;
      sum += t.vruntime * weight(t.nice);
      total += weight(t.nice);
    }
    return total == 0 ? 0 : sum / total;
  }

  @override
  SchedState auto(SchedState s) {
    final now = s.time + 1;
    final notes = <String>[];
    final tasks = [...s.tasks];

    // One ms passes.
    for (final (i, t) in tasks.indexed) {
      if (t.state == RunState.running) {
        tasks[i] = t.copy(
          cpuMs: t.cpuMs + 1,
          usedInPeriod: t.usedInPeriod + 1,
          vruntime: t.vruntime + _scaled(1, t.nice),
          left: t.left - 1,
        );
      } else if (t.state == RunState.blocked) {
        tasks[i] = t.copy(left: t.left - 1);
      }
    }

    // Who stops running?
    for (final (i, t) in tasks.indexed) {
      if (t.state != RunState.running) continue;
      if (t.spec.runMs != null && t.left <= 0) {
        tasks[i] = t.copy(state: RunState.blocked, core: () => null, left: t.spec.sleepMs);
        notes.add('${t.name} asked to wait, so it gave up the CPU.');
      } else if (t.spec.quotaMs != null && t.usedInPeriod >= t.spec.quotaMs!) {
        tasks[i] = t.copy(state: RunState.frozen, core: () => null);
        notes.add('${t.name} hit its limit of ${t.spec.quotaMs} ms and is frozen.');
      } else if (s.timer && t.vruntime >= t.deadline - 1e-9) {
        tasks[i] = t.copy(
          state: RunState.ready,
          core: () => null,
          deadline: t.vruntime + _scaled(sliceMs, t.nice),
          readySince: now,
        );
      }
    }

    // Who wakes up?
    var woke = false;
    for (final (i, t) in tasks.indexed) {
      if (t.state == RunState.blocked && t.left <= 0) {
        // It was away, so it is owed time, but never more than one slice.
        final start = max(t.vruntime, _average(tasks) - _scaled(sliceMs, t.nice));
        tasks[i] = t.copy(
          state: RunState.ready,
          vruntime: start,
          deadline: start + _scaled(sliceMs, t.nice),
          left: t.spec.runMs,
          readySince: now,
        );
        notes.add('${t.name} woke up.');
        woke = true;
      }
      if (t.spec.quotaMs != null && now % t.spec.periodMs == 0) {
        final u = tasks[i];
        tasks[i] = u.copy(
          usedInPeriod: 0,
          state: u.state == RunState.frozen ? RunState.ready : u.state,
          readySince: u.state == RunState.frozen ? now : u.readySince,
        );
        if (u.state == RunState.frozen) notes.add('A new period: ${t.name} thaws.');
      }
    }

    // A task that just woke may push out one with a later deadline.
    if (woke && s.timer) {
      final avg = _average(tasks);
      for (final (i, t) in tasks.indexed) {
        if (t.state != RunState.running) continue;
        final better = tasks.any(
          (o) => o.state == RunState.ready && o.vruntime <= avg + 1e-9 && o.deadline < t.deadline - 1e-9,
        );
        if (better) tasks[i] = t.copy(state: RunState.ready, core: () => null, readySince: now);
      }
    }

    final ran = List.filled(cores, -1);
    for (final (i, t) in s.tasks.indexed) {
      if (t.state == RunState.running) ran[t.core!] = i;
    }
    final history = [...s.history, ran];
    return _fill(
      SchedState(
        now,
        tasks,
        s.timer,
        history.length > historyMs ? history.sublist(history.length - historyMs) : history,
        '',
      ),
      notes,
      before: s,
    );
  }

  /// Gives every empty core to the best ready task.
  SchedState _fill(SchedState s, List<String> notes, {SchedState? before}) {
    final tasks = [...s.tasks];
    for (var core = 0; core < cores; core++) {
      if (tasks.any((t) => t.core == core)) continue;
      final avg = _average(tasks);
      int? best;
      // First those who are owed time. If rounding leaves nobody, anyone ready.
      for (final owedOnly in [true, false]) {
        for (final (i, t) in tasks.indexed) {
          if (t.state != RunState.ready) continue;
          if (owedOnly && t.vruntime > avg + 1e-9) continue;
          if (best == null || t.deadline < tasks[best].deadline - 1e-9) best = i;
        }
        if (best != null) break;
      }
      if (best == null) continue;
      final t = tasks[best];
      tasks[best] = t.copy(
        state: RunState.running,
        core: () => core,
        worstWait: max(t.worstWait, s.time - t.readySince),
      );
      if (before != null) {
        final out = before.tasks.indexWhere((o) => o.core == core);
        if (out == best) {
          notes.add("${t.name}'s slice ended, but it is still owed time and carries on.");
        } else if (out >= 0 && tasks[out].state == RunState.ready) {
          notes.add('The timer took the CPU from ${tasks[out].name}. ${t.name} goes next.');
        } else {
          notes.add('${t.name} gets the CPU.');
        }
      }
    }
    return SchedState(s.time, tasks, s.timer, s.history, notes.join(' '));
  }

  @override
  SchedState act(SchedState s, SchedAction a) {
    switch (a) {
      case SetNice(:final task, :final nice):
        final t = s.tasks[task];
        final tasks = [...s.tasks];
        tasks[task] = t.copy(nice: nice, deadline: t.vruntime + _scaled(sliceMs, nice));
        return SchedState(s.time, tasks, s.timer, s.history, '${t.name} now has nice $nice.');
      case SetTimer(:final on):
        return SchedState(
          s.time,
          s.tasks,
          on,
          s.history,
          on ? 'The timer is back.' : 'No timer: the kernel has to wait until a program lets go.',
        );
      case AddTask(:final sleeper):
        if (s.tasks.length >= maxTasks) return s;
        final name = String.fromCharCode(65 + s.tasks.length);
        final spec = sleeper ? TaskSpec(name, runMs: 1, sleepMs: 9) : TaskSpec(name);
        final next = SchedState(s.time, [...s.tasks, _fresh(spec, _average(s.tasks), s.time)], s.timer, s.history, '');
        return _fill(next, ['$name joined: ${sleeper ? 'it mostly sleeps' : 'an endless loop'}.']);
    }
  }
}
