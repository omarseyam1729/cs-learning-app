import 'dart:math';

import '../../content/node.dart';
import '../../player/timeline.dart';

/// The classic five-stage pipeline, one instruction per cycle at best.
///
/// Registers are written in the first half of a cycle and read in the second.
/// Branches are decided in EX, so a wrong guess throws away two instructions.
const stages = ['IF', 'ID', 'EX', 'MEM', 'WB'];

class Instruction {
  Instruction(this.code, this.op, this.writes, this.reads, {this.mispredicted = false, this.squashed = false});

  static final _shape = RegExp(r'^(\w+)\s+(.*)$');
  static const _ops = {'add', 'sub', 'mul', 'and', 'or', 'xor', 'addi', 'lw', 'sw', 'beq', 'bne', 'nop'};

  factory Instruction.parse(String code, {bool mispredicted = false, bool squashed = false}) {
    if (code.trim() == 'nop') return Instruction('nop', 'nop', null, const {}, squashed: squashed);
    final m = _shape.firstMatch(code.trim());
    if (m == null || !_ops.contains(m[1])) {
      throw FormatException('"$code" should start with one of: ${_ops.join(', ')}');
    }
    final op = m[1]!;
    final regs = RegExp(r'\b[rx]\d+\b').allMatches(m[2]!).map((r) => r[0]!).toList();
    final writes = {'sw', 'beq', 'bne'}.contains(op) || regs.isEmpty ? null : regs.first;
    return Instruction(
      code.trim(),
      op,
      writes,
      {...writes == null ? regs : regs.skip(1)},
      mispredicted: mispredicted,
      squashed: squashed,
    );
  }

  final String code, op;
  final String? writes;
  final Set<String> reads;

  /// A branch the CPU guessed wrong, and the instructions it fetched by mistake.
  final bool mispredicted, squashed;
  bool get load => op == 'lw';
}

/// When each instruction is in which stage. Stages are 1-based cycles.
class Row {
  Row(this.fetch, this.decode, this.execute, this.why, [this.thrownAfter]);
  final int fetch, decode, execute;

  /// The last cycle of an instruction that should never have been fetched.
  final int? thrownAfter;

  /// Why it had to wait in ID, if it did.
  final String? why;
  int get memory => execute + 1;
  int get write => execute + 2;
  int get stall => execute - decode - 1;

  /// Short name of the stage at [cycle], "wait" for a stall, null if not there.
  String? at(int cycle) {
    if (cycle < fetch || cycle > (thrownAfter ?? write)) return null;
    if (cycle < decode) return cycle == fetch ? 'IF' : 'wait';
    if (cycle < execute) return cycle == decode ? 'ID' : 'wait';
    if (cycle <= write) return stages[cycle - execute + 2];
    return null;
  }
}

class PipelineModel extends SimModel<int, void> {
  PipelineModel(this.program, {this.forwarding = true, this.controls = const {}}) {
    _plan();
  }

  factory PipelineModel.fromConfig(Node n) {
    final program = <Instruction>[];
    for (final (i, v) in n.list('program').indexed) {
      var wrong = 0;
      String code;
      if (v is String) {
        code = v;
      } else {
        final o = Node(v, '${n.at('program')}[${i + 1}]', n.issues);
        code = o.str('code');
        wrong = o.flag('mispredicted') ? 2 : 0;
        o.done();
      }
      try {
        final late =
            program.length >= 2 && program[program.length - 2].mispredicted ||
            program.isNotEmpty && program.last.mispredicted;
        program.add(Instruction.parse(code, mispredicted: wrong > 0, squashed: late));
      } on FormatException catch (e) {
        n.fail('program', e.message);
      }
    }
    if (program.isEmpty || program.length > 8) n.fail('program', 'should have 1 to 8 instructions');
    final controls = n.stringsOr('controls').toSet();
    for (final c in controls) {
      if (c != 'forwarding') n.fail('controls', '"$c" is not one of: forwarding');
    }
    return PipelineModel(program, forwarding: n.flag('forwarding', or: true), controls: controls);
  }

  final List<Instruction> program;
  final bool forwarding;
  final Set<String> controls;
  final List<Row> rows = [];
  late final int cycles = [for (final (i, r) in rows.indexed) program[i].squashed ? 0 : r.write].reduce(max);
  int get done => program.where((i) => !i.squashed).length;

  PipelineModel withForwarding(bool on) => PipelineModel(program, forwarding: on, controls: controls);

  void _plan() {
    Row? prev;
    for (final (i, ins) in program.indexed) {
      var fetch = prev == null ? 1 : max(prev.fetch + 1, prev.decode);
      // After a wrong guess, the right path starts once the branch is decided.
      if (i >= 3 && program[i - 3].mispredicted) fetch = rows[i - 3].execute + 1;
      if (ins.squashed) {
        final branch = rows[program[i - 1].mispredicted ? i - 1 : i - 2];
        final decode = max(fetch + 1, prev!.execute);
        prev = Row(fetch, decode, decode + 1, null, branch.execute);
        rows.add(prev);
        continue;
      }
      final after = i >= 3 && program[i - 3].mispredicted ? null : prev;
      final decode = max(fetch + 1, after?.execute ?? 0);
      var execute = max(decode + 1, (after?.execute ?? 0) + 1);
      String? why;
      for (var j = i - 1; j >= 0; j--) {
        final w = program[j];
        if (w.squashed || w.writes == null || !ins.reads.contains(w.writes)) continue;
        // Only the latest writer of each register matters.
        if ([for (var m = j + 1; m < i; m++) program[m]].any((o) => !o.squashed && o.writes == w.writes)) continue;
        final ready = forwarding ? (w.load ? rows[j].memory + 1 : rows[j].execute + 1) : rows[j].write + 1;
        if (ready > execute) {
          execute = ready;
          why =
              '${ins.code.split(' ').first} waits for ${w.writes}, which ${w.code.split(' ').first} '
              '${forwarding ? 'is still loading' : 'has not written yet'}';
        }
      }
      prev = Row(fetch, decode, execute, why);
      rows.add(prev);
    }
  }

  /// What to say about cycle [c].
  String note(int c) {
    if (c == 0) return '';
    for (final (i, r) in rows.indexed) {
      if (program[i].mispredicted && c == r.execute) {
        return 'The branch is decided in EX, and the guess was wrong. Two instructions are thrown away.';
      }
    }
    for (final r in rows) {
      if (r.why != null && c > r.decode && c < r.execute) return 'Cycle $c: ${r.why}.';
    }
    if (c == cycles) {
      return '$done instructions in $cycles cycles: ${(cycles / done).toStringAsFixed(1)} cycles each.';
    }
    final busy = rows.map((r) => r.at(c)).where((s) => s != null && s != 'wait').length;
    return busy == 1 ? 'Cycle $c: one stage is busy.' : 'Cycle $c: $busy stages are busy at once.';
  }

  @override
  int get initial => 0;
  @override
  int? auto(int c) => c < cycles ? c + 1 : null;
  @override
  int act(int c, void action) => c;
}
