import '../../content/node.dart';
import '../../player/timeline.dart';

/// Steps through a program somebody else ran: the current line, the stack (or
/// registers), the heap (or memory) and what was printed. Nothing is computed
/// here, a lesson writes down what changes at each step.
class TraceVar {
  const TraceVar(this.name, this.value);
  final String name, value;

  /// Values written "->name" are pointers.
  String? get target => value.startsWith('->') ? value.substring(2) : null;
}

class TraceFrame {
  const TraceFrame(this.name, this.vars);
  final String name;
  final List<TraceVar> vars;
}

class TraceCell {
  const TraceCell(this.id, this.text, {this.freed = false});
  final String id, text;
  final bool freed;
}

class TraceState {
  const TraceState({
    this.step = 0,
    this.line = 0,
    this.frames = const [],
    this.heap = const [],
    this.out = '',
    this.note = '',
  });
  final int step, line;
  final List<TraceFrame> frames;
  final List<TraceCell> heap;
  final String out, note;
}

class TraceModel extends SimModel<TraceState, void> {
  TraceModel(this.code, this.left, this.right, this.states);

  factory TraceModel.fromConfig(Node n) {
    final code = n.strings('code');
    final states = [const TraceState()];
    for (final (i, s) in n.children('steps').indexed) {
      states.add(_step(states.last, s, i + 1, code.length));
      s.done();
    }
    if (states.length < 2) n.fail('steps', 'needs at least one');
    return TraceModel(code, n.strOr('left') ?? 'Stack', n.strOr('right') ?? 'Heap', states);
  }

  final List<String> code;
  final String left, right;
  final List<TraceState> states;

  static TraceState _step(TraceState old, Node n, int step, int lines) {
    final frames = [...old.frames];
    var heap = [...old.heap];
    if (n.flag('ret')) {
      if (frames.isEmpty) n.fail('ret', 'no function is running');
      frames.removeLast();
    }
    final call = n.strOr('call');
    if (call != null) frames.add(TraceFrame(call, const []));
    if (n.raw('vars') != null) {
      final vars = n.child('vars');
      for (final key in vars.keys) {
        // "main.x" reaches into another frame.
        final dot = key.indexOf('.');
        var f = dot < 0 ? frames.length - 1 : frames.lastIndexWhere((f) => f.name == key.substring(0, dot));
        final name = f < 0 || dot < 0 ? key : key.substring(dot + 1);
        if (f < 0) f = frames.length - 1;
        if (f < 0) vars.fail(key, 'no function is running yet: use "call" first');
        final v = TraceVar(name, vars.str(key));
        final list = [...frames[f].vars];
        final at = list.indexWhere((o) => o.name == name);
        at < 0 ? list.add(v) : list[at] = v;
        frames[f] = TraceFrame(frames[f].name, list);
      }
    }
    for (final name in n.stringsOr('unset')) {
      final f = frames.lastIndexWhere((f) => f.vars.any((v) => v.name == name));
      if (f < 0) n.fail('unset', 'there is no "$name"');
      frames[f] = TraceFrame(frames[f].name, [
        for (final v in frames[f].vars)
          if (v.name != name) v,
      ]);
    }
    if (n.raw('heap') != null) {
      final h = n.child('heap');
      for (final key in h.keys) {
        final cell = TraceCell(key, h.str(key));
        final at = heap.indexWhere((o) => o.id == key);
        at < 0 ? heap.add(cell) : heap[at] = cell;
      }
    }
    for (final id in n.stringsOr('free')) {
      if (!heap.any((c) => c.id == id)) n.fail('free', 'there is no "$id"');
      heap = [for (final c in heap) c.id == id ? TraceCell(id, c.text, freed: true) : c];
    }
    final drop = n.stringsOr('drop');
    heap = [
      for (final c in heap)
        if (!drop.contains(c.id)) c,
    ];
    final line = n.integer('line', or: old.line);
    if (line < 1 || line > lines) n.fail('line', 'should be from 1 to $lines');
    return TraceState(
      step: step,
      line: line,
      frames: frames,
      heap: heap,
      out: old.out + (n.strOr('out') ?? ''),
      note: n.note('note'),
    );
  }

  int get longestNote => states.fold(0, (m, s) => s.note.length > m ? s.note.length : m);

  @override
  TraceState get initial => states.first;
  @override
  TraceState? auto(TraceState s) => s.step + 1 < states.length ? states[s.step + 1] : null;
  @override
  TraceState act(TraceState s, void action) => s;
}
