import '../../content/node.dart';

/// Gates and wires. Feedback is allowed, so latches work: outputs start from
/// what they were and settle.
class Gate {
  Gate(this.id, this.op, this.inputs, [this.at]);
  final String id, op;
  final List<String> inputs;

  /// Column and row, when the automatic places aren't good enough.
  final (double, double)? at;
}

class LogicModel {
  LogicModel(this.inputs, this.gates, this.outputs, this.start, this.table);

  static const _sizes = {
    'not': (1, 1), 'buffer': (1, 1), 'and': (2, 4), 'or': (2, 4), 'xor': (2, 3), //
    'nand': (2, 4), 'nor': (2, 4), 'xnor': (2, 2), 'dff': (2, 2), 'mux': (3, 3),
  };

  factory LogicModel.fromConfig(Node n) {
    final inputs = n.strings('inputs');
    final gates = <Gate>[];
    for (final g in n.children('gates')) {
      final op = g.oneOf('op', _sizes.keys.toSet());
      final gate = Gate(g.str('id'), op, g.strings('in'), _place(g));
      final (lo, hi) = _sizes[op]!;
      if (gate.inputs.length < lo || gate.inputs.length > hi) {
        g.fail('in', '"$op" takes ${lo == hi ? lo : '$lo to $hi'} inputs');
      }
      gates.add(gate);
      g.done();
    }
    final known = {...inputs, for (final g in gates) g.id};
    if (known.length != inputs.length + gates.length) n.fail('gates', 'two things share an id');
    for (final g in gates) {
      for (final i in g.inputs) {
        if (!known.contains(i)) n.fail('gates', '"${g.id}" reads "$i", which doesn’t exist');
      }
    }
    final outputs = <String, String>{};
    final out = n.child('outputs');
    for (final k in out.keys) {
      final from = out.str(k);
      if (!known.contains(from)) out.fail(k, 'there is no "$from"');
      outputs[k] = from;
    }
    final start = <String, bool>{};
    for (final s in n.stringsOr('on')) {
      if (!known.contains(s)) n.fail('on', 'there is no "$s"');
      start[s] = true;
    }
    final table = n.flag('table');
    if (table && inputs.length > 3) n.fail('table', 'a table fits up to three inputs');
    return LogicModel(inputs, gates, outputs, start, table);
  }

  static (double, double)? _place(Node g) {
    if (g.raw('at') == null) return null;
    final at = g.list('at');
    if (at case [num x, num y]) return (x.toDouble(), y.toDouble());
    g.fail('at', 'should be [column, row]');
  }

  final List<String> inputs;
  final List<Gate> gates;

  /// Name on the right-hand side, and where it comes from.
  final Map<String, String> outputs;
  final Map<String, bool> start;
  final bool table;

  Map<String, bool> get initial =>
      settle({for (final i in inputs) i: start[i] ?? false, for (final g in gates) g.id: start[g.id] ?? false});

  Map<String, bool> toggle(Map<String, bool> v, String input) {
    final next = {...v, input: !v[input]!};
    // Flip-flops take their input at the moment the clock rises.
    for (final g in gates.where((g) => g.op == 'dff')) {
      if (!v[g.inputs[1]]! && next[g.inputs[1]]!) next[g.id] = v[g.inputs[0]]!;
    }
    return settle(next);
  }

  Map<String, bool> settle(Map<String, bool> v) {
    final s = {...v};
    for (var round = 0; round < gates.length * 2 + 2; round++) {
      var changed = false;
      for (final g in gates) {
        final now = eval(g, s);
        if (now != s[g.id]) {
          s[g.id] = now;
          changed = true;
        }
      }
      if (!changed) break;
    }
    return s;
  }

  static bool eval(Gate g, Map<String, bool> s) {
    final i = [for (final x in g.inputs) s[x]!];
    final ones = i.where((b) => b).length;
    return switch (g.op) {
      'not' => !i[0],
      'buffer' => i[0],
      'and' => ones == i.length,
      'nand' => ones != i.length,
      'or' => ones > 0,
      'nor' => ones == 0,
      'xor' => ones.isOdd,
      'xnor' => ones.isEven,
      // The third input chooses between the first two.
      'mux' => i[2] ? i[1] : i[0],
      _ => s[g.id]!,
    };
  }

  /// Column of each gate: one past its latest input, ignoring feedback.
  late final Map<String, int> depth = () {
    final d = {for (final i in inputs) i: 0};
    for (final g in gates) {
      d[g.id] = 1 + g.inputs.map((i) => d[i] ?? 0).reduce((a, b) => a > b ? a : b);
    }
    return d;
  }();
}
