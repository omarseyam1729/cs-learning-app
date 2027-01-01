import '../../content/node.dart';
import '../../player/timeline.dart';

/// The MESI protocol for a single cache line that may hold several variables.
class CoState {
  const CoState({
    required this.letters,
    required this.copies,
    required this.memory,
    this.next = 0,
    this.messages = 0,
    this.bus = const [],
    this.actor,
    this.note = '',
  });

  /// M, E, S or I for each core.
  final List<String> letters;
  final List<Map<String, int>> copies;
  final Map<String, int> memory;

  /// Place in the script.
  final int next;

  /// Times the bus was needed.
  final int messages;

  /// (from, to, label): a core, or -1 for memory.
  final List<(int, int, String)> bus;
  final int? actor;
  final String note;
}

class CoAction {
  const CoAction(this.core, this.write, this.name);
  final int core;
  final bool write;
  final String name;
}

class CoherenceModel extends SimModel<CoState, CoAction> {
  CoherenceModel(this.cores, this.line, this.script, this.buttons);

  factory CoherenceModel.fromConfig(Node n) {
    final cores = n.integer('cores', or: 2);
    if (cores < 2 || cores > 3) n.fail('cores', 'should be 2 or 3');
    final line = n.raw('line') == null ? const ['x'] : n.strings('line');
    CoAction action(String key, String s) {
      final m = RegExp(r'^(\d)([rw]) (\w+)$').firstMatch(s);
      if (m == null || int.parse(m[1]!) >= cores || !line.contains(m[3])) {
        n.fail(key, '"$s" should look like "0r ${line.first}" or "1w ${line.first}"');
      }
      return CoAction(int.parse(m[1]!), m[2] == 'w', m[3]!);
    }

    return CoherenceModel(
      cores,
      line,
      [for (final s in n.stringsOr('script')) action('script', s)],
      [for (final s in n.stringsOr('buttons')) action('buttons', s)],
    );
  }

  final int cores;
  final List<String> line;
  final List<CoAction> script, buttons;

  @override
  CoState get initial => CoState(
    letters: List.filled(cores, 'I'),
    copies: List.filled(cores, const {}),
    memory: {for (final v in line) v: 0},
  );

  @override
  CoState? auto(CoState s) => s.next < script.length ? _apply(s, script[s.next], s.next + 1) : null;

  @override
  CoState act(CoState s, CoAction action) => _apply(s, action, s.next);

  CoState _apply(CoState s, CoAction a, int next) {
    final me = a.core;
    final letters = [...s.letters];
    final copies = [...s.copies];
    var memory = s.memory;
    final bus = <(int, int, String)>[];
    final others = [
      for (var i = 0; i < cores; i++)
        if (i != me && letters[i] != 'I') i,
    ];
    final had = letters[me];
    String note;
    Map<String, int> fetch() {
      final owner = others.where((i) => letters[i] == 'M').firstOrNull;
      if (owner != null) {
        memory = copies[owner];
        bus.add((owner, me, 'data'));
        return copies[owner];
      }
      bus.add((-1, me, 'data'));
      return memory;
    }

    if (!a.write) {
      if (had != 'I') {
        note = 'Core $me has the line already ($had). No message is needed.';
      } else {
        final dirty = others.any((i) => letters[i] == 'M');
        copies[me] = fetch();
        for (final i in others) {
          letters[i] = 'S';
        }
        letters[me] = others.isEmpty ? 'E' : 'S';
        note = others.isEmpty
            ? 'Core $me loads the line. Nobody else has it: Exclusive.'
            : dirty
            ? 'Only the other cache had the newest value. It passes it on, and both are now Shared.'
            : 'Core $me loads the line. Several caches have it now: Shared.';
      }
    } else {
      if (had == 'I') {
        copies[me] = fetch();
        note = others.isEmpty
            ? 'Core $me loads the line in order to change it: Modified.'
            : 'Core $me needs the line for itself. Every other copy becomes Invalid.';
      } else if (had == 'S') {
        note = 'Core $me tells the others to drop their copies. Then it may write: Modified.';
      } else {
        note = had == 'E'
            ? 'Nobody else has a copy, so core $me writes without asking: Modified.'
            : 'The line is already Modified here. Writing again costs nothing.';
      }
      for (final i in others) {
        if (!bus.any((b) => b.$1 == i)) bus.add((me, i, 'drop it'));
        letters[i] = 'I';
      }
      letters[me] = 'M';
      copies[me] = {...copies[me], a.name: copies[me][a.name]! + 1};
    }
    return CoState(
      letters: letters,
      copies: copies,
      memory: memory,
      next: next,
      messages: s.messages + (bus.isEmpty ? 0 : 1),
      bus: bus,
      actor: me,
      note: note,
    );
  }
}
