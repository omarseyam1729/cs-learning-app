import '../../content/node.dart';

/// The small language thread programs are written in. One line is one step
/// that nothing can interrupt.
enum Op {
  mov,
  load,
  loadAcq,
  store,
  storeRel,
  add,
  sub, //
  atomicAdd,
  cas,
  fence,
  lock,
  unlock,
  wait,
  signal,
  broadcast, //
  jmp,
  beq,
  bne,
  blt,
}

class _Form {
  const _Form(this.op, this.args);
  final Op op;

  /// r register, v shared variable, x register or number, m lock,
  /// c condition variable, l label.
  final String args;
}

const _forms = {
  'mov': _Form(Op.mov, 'rx'),
  'load': _Form(Op.load, 'rv'),
  'load.acq': _Form(Op.loadAcq, 'rv'),
  'store': _Form(Op.store, 'vx'),
  'store.rel': _Form(Op.storeRel, 'vx'),
  'add': _Form(Op.add, 'rx'),
  'sub': _Form(Op.sub, 'rx'),
  'atomic_add': _Form(Op.atomicAdd, 'vx'),
  'cas': _Form(Op.cas, 'rvxx'),
  'fence': _Form(Op.fence, ''),
  'lock': _Form(Op.lock, 'm'),
  'unlock': _Form(Op.unlock, 'm'),
  'wait': _Form(Op.wait, 'cm'),
  'signal': _Form(Op.signal, 'c'),
  'broadcast': _Form(Op.broadcast, 'c'),
  'jmp': _Form(Op.jmp, 'l'),
  'beq': _Form(Op.beq, 'xxl'),
  'bne': _Form(Op.bne, 'xxl'),
  'blt': _Form(Op.blt, 'xxl'),
};

class Instr {
  Instr(this.op, this.args, this.line);
  final Op op;
  final List<String> args;

  /// Index into [Program.lines].
  final int line;
}

class Program {
  Program(this.name, this.lines, this.code, this.labels);
  final String name;

  /// As written, for display. Lines starting with # are captions and lines
  /// ending with : are labels; neither is a step.
  final List<String> lines;
  final List<Instr> code;
  final Map<String, int> labels;

  static final _register = RegExp(r'^r\d+$');
  static final _number = RegExp(r'^-?\d+$');
  static final _name = RegExp(r'^[a-zA-Z_]\w*$');

  static Program parse(Node n, Set<String> vars, Set<String> locks) {
    final lines = n.strings('code');
    final code = <Instr>[];
    final labels = <String, int>{};
    Never bad(int i, String why) => throw ContentError('${n.at('code')} line ${i + 1}', '"${lines[i]}": $why');

    for (final (i, raw) in lines.indexed) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.endsWith(':')) {
        labels[line.substring(0, line.length - 1)] = code.length;
        continue;
      }
      final space = line.indexOf(' ');
      final word = space < 0 ? line : line.substring(0, space);
      final args = space < 0 ? <String>[] : [for (final a in line.substring(space).split(',')) a.trim()];
      final form = _forms[word];
      if (form == null) bad(i, 'unknown instruction. Known: ${_forms.keys.join(', ')}');
      if (args.length != form.args.length) bad(i, '$word takes ${form.args.length} values, found ${args.length}');
      for (final (j, a) in args.indexed) {
        final ok = switch (form.args[j]) {
          'r' => _register.hasMatch(a),
          'x' => _register.hasMatch(a) || _number.hasMatch(a),
          'v' => vars.contains(a),
          'm' => locks.contains(a),
          _ => _name.hasMatch(a),
        };
        if (!ok) {
          bad(i, switch (form.args[j]) {
            'r' => '"$a" should be a register such as r1',
            'x' => '"$a" should be a register or a number',
            'v' => '"$a" is not listed in "shared"',
            'm' => '"$a" is not listed in "locks"',
            _ => '"$a" is not a valid name',
          });
        }
      }
      code.add(Instr(form.op, args, i));
    }
    for (final c in code) {
      if (c.op.index >= Op.jmp.index && !labels.containsKey(c.args.last)) {
        bad(c.line, 'there is no label "${c.args.last}:"');
      }
    }
    final name = n.str('name');
    n.done();
    if (code.isEmpty) n.fail('code', 'has no instructions');
    return Program(name, lines, code, labels);
  }
}

/// A condition such as "counter == 9 && A.r1 != 0". && binds before ||.
class Condition {
  Condition(this.text, this._any);
  final String text;
  final List<List<(String, String, String)>> _any;

  static final _part = RegExp(r'^\s*([\w.]+)\s*(==|!=|<=|>=|<|>)\s*([\w.-]+)\s*$');

  static Condition parse(String text) => Condition(text, [
    for (final or in text.split('||'))
      [
        for (final and in or.split('&&'))
          switch (_part.firstMatch(and)) {
            null => throw FormatException('can\'t read "${and.trim()}", write for example counter == 9'),
            final m => (m[1]!, m[2]!, m[3]!),
          },
      ],
  ]);

  Iterable<String> get names sync* {
    for (final and in _any) {
      for (final (a, _, b) in and) {
        if (int.tryParse(a) == null) yield a;
        if (int.tryParse(b) == null) yield b;
      }
    }
  }

  bool test(int Function(String name) value) {
    int v(String s) => int.tryParse(s) ?? value(s);
    return _any.any(
      (and) => and.every((p) {
        final (a, op, b) = (v(p.$1), p.$2, v(p.$3));
        return switch (op) {
          '==' => a == b,
          '!=' => a != b,
          '<' => a < b,
          '>' => a > b,
          '<=' => a <= b,
          _ => a >= b,
        };
      }),
    );
  }
}
