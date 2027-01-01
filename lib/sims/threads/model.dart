import 'dart:collection';

import '../../content/node.dart';
import '../../player/timeline.dart';
import 'program.dart';

/// How stores reach shared memory.
///
/// sc:  at once, in order. What everybody imagines.
/// tso: through a first-in first-out buffer per core, as on x86.
/// arm: through a buffer that may empty in any order, except that stores to
///      one variable keep their order and a release store waits for all
///      earlier ones. Real ARM cores may also reorder loads, which this
///      model does not show.
enum MemoryModel { sc, tso, arm }

enum ThreadStatus { ready, blocked, waiting, done }

class Pending {
  const Pending(this.name, this.value, this.release);
  final String name;
  final int value;
  final bool release;
}

class Thread {
  const Thread({
    this.pc = 0,
    this.regs = const {},
    this.buffer = const [],
    this.status = ThreadStatus.ready,
    this.on,
    this.relock,
  });
  final int pc;
  final Map<String, int> regs;
  final List<Pending> buffer;
  final ThreadStatus status;

  /// The lock or condition variable it is asleep on.
  final String? on;

  /// After a wait, the lock it has to take back before going on.
  final String? relock;

  Thread copy({
    int? pc,
    Map<String, int>? regs,
    List<Pending>? buffer,
    ThreadStatus? status,
    String? Function()? on,
    String? Function()? relock,
  }) => Thread(
    pc: pc ?? this.pc,
    regs: regs ?? this.regs,
    buffer: buffer ?? this.buffer,
    status: status ?? this.status,
    on: on == null ? this.on : on(),
    relock: relock == null ? this.relock : relock(),
  );
}

enum EffectKind { none, load, store, buffer, drain, atomic, local, lock, unlock, sleep, wake, fence }

/// What the last step did, so the painter can show it moving.
class Effect {
  const Effect(this.kind, this.thread, {this.name, this.value});
  final EffectKind kind;
  final int thread;
  final String? name;
  final int? value;
}

class LabState {
  const LabState({
    required this.threads,
    required this.memory,
    required this.owners,
    required this.seed,
    this.effect = const Effect(EffectKind.none, 0),
    this.note = '',
    this.steps = 0,
  });
  final List<Thread> threads;
  final Map<String, int> memory;
  final Map<String, int?> owners;
  final int seed, steps;
  final Effect effect;
  final String note;

  bool get finished => threads.every((t) => t.status == ThreadStatus.done && t.buffer.isEmpty);

  /// Everything that decides what can happen next, and nothing else.
  String get key {
    final b = StringBuffer();
    for (final t in threads) {
      b.write('${t.pc},${t.status.index},${t.on},${t.relock}');
      for (final r in t.regs.keys.toList()..sort()) {
        b.write(',$r=${t.regs[r]}');
      }
      for (final p in t.buffer) {
        b.write(',${p.name}:${p.value}${p.release ? '!' : ''}');
      }
      b.write('|');
    }
    b
      ..write(memory.values.join(','))
      ..write('|')
      ..write(owners.values.join(','));
    return b.toString();
  }
}

sealed class LabAction {
  const LabAction(this.thread);
  final int thread;
}

/// Let a thread do one instruction.
class RunStep extends LabAction {
  const RunStep(super.thread);
}

/// Let one waiting store reach shared memory.
class DrainStep extends LabAction {
  const DrainStep(super.thread, this.slot);
  final int slot;
}

/// One way the program can end, and how to get there.
class Ending {
  Ending(this.label, this.good, this.deadlock, this.path);
  final String label;
  final bool good, deadlock;
  final List<LabAction> path;
}

class Exploration {
  Exploration(this.endings, this.states, this.complete);
  final List<Ending> endings;
  final int states;

  /// False if it gave up before seeing every ordering.
  final bool complete;
}

class ThreadLabModel extends SimModel<LabState, LabAction> {
  ThreadLabModel({
    required this.programs,
    required this.shared,
    required this.locks,
    required this.memoryModel,
    required this.show,
    this.expect,
  });

  factory ThreadLabModel.fromConfig(Node c) {
    final shared = <String, int>{};
    final s = c.child('shared');
    for (final k in s.keys) {
      shared[k] = s.integer(k);
    }
    final locks = c.stringsOr('locks');
    final programs = [for (final t in c.children('threads')) Program.parse(t, shared.keys.toSet(), locks.toSet())];
    if (programs.isEmpty || programs.length > 3) c.fail('threads', 'should hold 1 to 3 threads');
    final model = MemoryModel.values.byName(c.oneOf('memory', {'sc', 'tso', 'arm'}, or: 'sc'));

    void checkName(String key, String name) {
      final dot = name.split('.');
      final known = dot.length == 2
          ? programs.any((p) => p.name == dot[0]) && RegExp(r'^r\d+$').hasMatch(dot[1])
          : shared.containsKey(name);
      if (!known) c.fail(key, '"$name" is neither a shared variable nor a register such as A.r1');
    }

    Condition? expect;
    final text = c.strOr('expect');
    if (text != null) {
      try {
        expect = Condition.parse(text);
      } on FormatException catch (e) {
        c.fail('expect', e.message);
      }
      for (final n in expect.names) {
        checkName('expect', n);
      }
    }
    final show = c.has('show') ? c.strings('show') : shared.keys.toList();
    for (final n in show) {
      checkName('show', n);
    }
    return ThreadLabModel(
      programs: programs,
      shared: shared,
      locks: locks,
      memoryModel: model,
      show: show,
      expect: expect,
    );
  }

  final List<Program> programs;
  final Map<String, int> shared;
  final List<String> locks;
  final MemoryModel memoryModel;
  final List<String> show;
  final Condition? expect;

  @override
  late final LabState initial = LabState(
    threads: [for (final _ in programs) const Thread()],
    memory: shared,
    owners: {for (final l in locks) l: null},
    seed: 20270101,
  );

  // What can happen ----------------------------------------------------------

  bool canRun(LabState s, int t) => s.threads[t].status == ThreadStatus.ready;

  bool canDrain(LabState s, int t, int slot) {
    final b = s.threads[t].buffer;
    if (slot >= b.length) return false;
    if (slot == 0) return true;
    if (memoryModel != MemoryModel.arm || b[slot].release) return false;
    return !b.take(slot).any((p) => p.name == b[slot].name);
  }

  List<LabAction> choices(LabState s) => [
    for (var t = 0; t < programs.length; t++) ...[
      if (canRun(s, t)) RunStep(t),
      for (var i = 0; i < s.threads[t].buffer.length; i++)
        if (canDrain(s, t, i)) DrainStep(t, i),
    ],
  ];

  bool deadlocked(LabState s) => !s.finished && choices(s).isEmpty;

  @override
  LabState? auto(LabState s) {
    final all = choices(s);
    if (all.isEmpty) return null;
    final seed = _nextSeed(s.seed);
    return _step(s, all[(seed >> 8) % all.length], seed);
  }

  @override
  LabState act(LabState s, LabAction a) => _step(s, a, s.seed);

  static int _nextSeed(int x) => (x * 1103515245 + 12345) & 0x7fffffff;

  // One step -----------------------------------------------------------------

  LabState _step(LabState s, LabAction a, int seed) {
    final threads = [...s.threads];
    final memory = {...s.memory};
    final owners = {...s.owners};
    final me = a.thread;
    final who = programs[me].name;
    var t = threads[me];

    LabState done(Effect effect, String note) {
      if (t.status == ThreadStatus.ready && t.pc >= programs[me].code.length) {
        t = t.copy(status: ThreadStatus.done);
      }
      threads[me] = t;
      return LabState(
        threads: threads,
        memory: memory,
        owners: owners,
        seed: seed,
        effect: effect,
        note: note,
        steps: s.steps + 1,
      );
    }

    if (a is DrainStep) {
      if (!canDrain(s, me, a.slot)) return s;
      final p = t.buffer[a.slot];
      memory[p.name] = p.value;
      t = t.copy(buffer: [...t.buffer]..removeAt(a.slot));
      return done(
        Effect(EffectKind.drain, me, name: p.name, value: p.value),
        "$who's ${p.name} = ${p.value} reaches shared memory. Now everybody can see it.",
      );
    }
    if (!canRun(s, me)) return s;

    void drainAll() {
      for (final p in t.buffer) {
        memory[p.name] = p.value;
      }
      t = t.copy(buffer: const []);
    }

    void wakeOne(ThreadStatus from, String on) {
      for (final (i, o) in threads.indexed) {
        if (i != me && o.status == from && o.on == on) {
          threads[i] = o.copy(status: ThreadStatus.ready, on: () => null);
          return;
        }
      }
    }

    /// Takes [lock] and returns true, or goes to sleep on it.
    bool take(String lock) {
      if (owners[lock] == null) {
        owners[lock] = me;
        return true;
      }
      t = t.copy(status: ThreadStatus.blocked, on: () => lock);
      return false;
    }

    final relock = t.relock;
    if (relock != null) {
      if (!take(relock)) {
        return done(
          Effect(EffectKind.sleep, me, name: relock),
          '$who was woken but needs $relock back first. It sleeps.',
        );
      }
      t = t.copy(pc: t.pc + 1, relock: () => null);
      return done(Effect(EffectKind.lock, me, name: relock), '$who has $relock again and goes on.');
    }

    final i = programs[me].code[t.pc];
    final x = i.args;
    int val(String s) => int.tryParse(s) ?? t.regs[s] ?? 0;
    void set(String r, int v) => t = t.copy(regs: {...t.regs, r: v});
    void next() => t = t.copy(pc: t.pc + 1);

    switch (i.op) {
      case Op.mov:
        set(x[0], val(x[1]));
        next();
        return done(Effect(EffectKind.local, me), '$who sets ${x[0]} to ${t.regs[x[0]]}.');
      case Op.load || Op.loadAcq:
        final own = t.buffer.where((p) => p.name == x[1]);
        final v = own.isEmpty ? memory[x[1]]! : own.last.value;
        set(x[0], v);
        next();
        return done(
          Effect(EffectKind.load, me, name: x[1], value: v),
          own.isEmpty ? '$who reads ${x[1]} and gets $v.' : '$who reads ${x[1]} and finds $v in its own store buffer.',
        );
      case Op.store || Op.storeRel:
        final v = val(x[1]);
        next();
        if (memoryModel == MemoryModel.sc) {
          memory[x[0]] = v;
          return done(Effect(EffectKind.store, me, name: x[0], value: v), '$who writes $v to ${x[0]}.');
        }
        t = t.copy(buffer: [...t.buffer, Pending(x[0], v, i.op == Op.storeRel)]);
        return done(
          Effect(EffectKind.buffer, me, name: x[0], value: v),
          '$who puts ${x[0]} = $v in its store buffer. Nobody else can see it yet.',
        );
      case Op.add || Op.sub:
        set(x[0], val(x[0]) + (i.op == Op.add ? val(x[1]) : -val(x[1])));
        next();
        return done(Effect(EffectKind.local, me), '$who now has ${t.regs[x[0]]} in ${x[0]}. Only $who can see that.');
      case Op.atomicAdd:
        drainAll();
        memory[x[0]] = memory[x[0]]! + val(x[1]);
        next();
        return done(
          Effect(EffectKind.atomic, me, name: x[0], value: memory[x[0]]),
          '$who reads, adds and writes ${x[0]} in one step. It is now ${memory[x[0]]}.',
        );
      case Op.cas:
        drainAll();
        final hit = memory[x[1]] == val(x[2]);
        if (hit) memory[x[1]] = val(x[3]);
        set(x[0], hit ? 1 : 0);
        next();
        return done(
          Effect(EffectKind.atomic, me, name: x[1], value: memory[x[1]]),
          hit
              ? '${x[1]} was still ${val(x[2])}, so $who sets it to ${memory[x[1]]}.'
              : '${x[1]} is ${memory[x[1]]}, not ${val(x[2])}. $who changes nothing.',
        );
      case Op.fence:
        final n = t.buffer.length;
        drainAll();
        next();
        return done(
          Effect(EffectKind.fence, me),
          n == 0 ? '$who reaches a fence with nothing waiting.' : '$who waits at the fence until its stores are out.',
        );
      case Op.lock:
        drainAll();
        if (!take(x[0])) {
          final owner = owners[x[0]]!;
          return done(
            Effect(EffectKind.sleep, me, name: x[0]),
            owner == me
                ? '$who already holds ${x[0]} and now waits for itself. For ever.'
                : '${programs[owner].name} holds ${x[0]}, so $who goes to sleep.',
          );
        }
        next();
        return done(Effect(EffectKind.lock, me, name: x[0]), '$who takes ${x[0]}.');
      case Op.unlock:
        next();
        if (owners[x[0]] != me) {
          return done(Effect(EffectKind.none, me), "$who unlocks ${x[0]}, which it doesn't hold. That is a bug.");
        }
        drainAll();
        owners[x[0]] = null;
        wakeOne(ThreadStatus.blocked, x[0]);
        return done(Effect(EffectKind.unlock, me, name: x[0]), '$who lets go of ${x[0]}.');
      case Op.wait:
        if (owners[x[1]] != me) {
          next();
          return done(Effect(EffectKind.none, me), '$who waits without holding ${x[1]}. That is a bug.');
        }
        drainAll();
        owners[x[1]] = null;
        wakeOne(ThreadStatus.blocked, x[1]);
        t = t.copy(status: ThreadStatus.waiting, on: () => x[0], relock: () => x[1]);
        return done(Effect(EffectKind.sleep, me, name: x[0]), '$who lets go of ${x[1]} and sleeps until ${x[0]}.');
      case Op.signal || Op.broadcast:
        final asleep = threads.where((o) => o.status == ThreadStatus.waiting && o.on == x[0]).length;
        for (var n = 0; n < (i.op == Op.signal ? 1 : asleep); n++) {
          wakeOne(ThreadStatus.waiting, x[0]);
        }
        next();
        return done(
          Effect(EffectKind.wake, me, name: x[0]),
          asleep == 0 ? '$who signals ${x[0]}. Nobody was waiting, so it is lost.' : '$who signals ${x[0]}.',
        );
      case Op.jmp || Op.beq || Op.bne || Op.blt:
        final go = switch (i.op) {
          Op.beq => val(x[0]) == val(x[1]),
          Op.bne => val(x[0]) != val(x[1]),
          Op.blt => val(x[0]) < val(x[1]),
          _ => true,
        };
        t = t.copy(pc: go ? programs[me].labels[x.last]! : t.pc + 1);
        return done(Effect(EffectKind.local, me), go ? '$who jumps to ${x.last}.' : '$who carries on.');
    }
  }

  // Endings ------------------------------------------------------------------

  int value(LabState s, String name) {
    final dot = name.split('.');
    if (dot.length == 1) return s.memory[name]!;
    return s.threads[programs.indexWhere((p) => p.name == dot[0])].regs[dot[1]] ?? 0;
  }

  String label(LabState s) => deadlocked(s) ? 'deadlock' : [for (final n in show) '$n = ${value(s, n)}'].join(', ');

  bool good(LabState s) => !deadlocked(s) && (expect?.test((n) => value(s, n)) ?? true);

  /// Tries every possible ordering, shortest first.
  Exploration explore({int limit = 60000}) {
    final parent = <String, (String, LabAction)?>{initial.key: null};
    final queue = Queue.of([initial]);
    final endings = <String, Ending>{};
    var complete = true;
    while (queue.isNotEmpty) {
      final s = queue.removeFirst();
      final key = s.key;
      final all = choices(s);
      if (all.isEmpty) {
        endings.putIfAbsent(label(s), () {
          final path = <LabAction>[];
          for (var p = parent[key]; p != null; p = parent[p.$1]) {
            path.add(p.$2);
          }
          return Ending(label(s), good(s), deadlocked(s), path.reversed.toList());
        });
        continue;
      }
      for (final a in all) {
        final n = act(s, a);
        final k = n.key;
        if (parent.containsKey(k)) continue;
        if (parent.length >= limit) {
          complete = false;
          continue;
        }
        parent[k] = (key, a);
        queue.add(n);
      }
    }
    final list = endings.values.toList()..sort((a, b) => a.label.compareTo(b.label));
    return Exploration(list, parent.length, complete);
  }

  /// Runs the program [runs] times in random orders and counts the endings.
  Map<String, int> sample(int runs, {int maxSteps = 500}) {
    final counts = <String, int>{};
    var seed = initial.seed;
    for (var r = 0; r < runs; r++) {
      var s = initial;
      for (var n = 0; n < maxSteps; n++) {
        final all = choices(s);
        if (all.isEmpty) break;
        seed = _nextSeed(seed);
        s = act(s, all[(seed >> 8) % all.length]);
      }
      final l = choices(s).isEmpty ? label(s) : 'still running';
      counts[l] = (counts[l] ?? 0) + 1;
    }
    return counts;
  }
}
