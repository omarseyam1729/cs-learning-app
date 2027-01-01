import '../../content/models.dart';
import '../../content/node.dart';
import '../../player/timeline.dart';

/// A scripted animation: things on a map, or columns in a ladder diagram, and
/// a list of steps that send messages between them. Everything is JSON, so
/// most lessons need no code of their own.
class StoryNode {
  StoryNode(this.id, this.label, this.icon, this.color, this.x, this.y, this.text, this.hidden);
  final String id, label, color;
  final String? icon;

  /// Column (may be halfway between two) and row.
  final double x;
  final int y;
  final List<String> text;
  final bool hidden;
}

class StoryMove {
  StoryMove(this.from, this.to, this.label, this.color, this.lost);
  final String from, to, label, color;
  final bool lost;
}

class StoryStep {
  StoryStep(this.note, this.moves, this.set, this.mark, this.show, this.hide, this.link, this.unlink, this.ask);
  final String note;
  final List<StoryMove> moves;
  final Map<String, List<String>> set;
  final Set<String> mark, show, hide;
  final List<(String, String)> link, unlink;
  final List<StoryChoice> ask;
}

class StoryChoice {
  StoryChoice(this.label, this.steps);
  final String label;
  final List<StoryStep> steps;
}

class StoryState {
  const StoryState({
    required this.steps,
    required this.next,
    required this.texts,
    required this.hidden,
    required this.links,
    this.marks = const {},
    this.moves = const [],
    this.rows = const [],
    this.ask = const [],
    this.note = '',
  });

  /// What is still to come starts at [next] in [steps].
  final List<StoryStep> steps;
  final int next;
  final Map<String, List<String>> texts;
  final Set<String> hidden, marks;
  final List<(String, String)> links;

  /// Sent in this very step.
  final List<StoryMove> moves;

  /// Everything sent so far, for the ladder.
  final List<StoryMove> rows;

  /// Waiting for the learner to choose.
  final List<StoryChoice> ask;
  final String note;
}

class StoryModel extends SimModel<StoryState, int> {
  StoryModel(this.ladder, this.nodes, this.links, this.steps, this.visibleRows) {
    _measure(initial);
  }

  factory StoryModel.fromConfig(Node n) {
    final ladder = n.oneOf('layout', {'map', 'ladder'}, or: 'map') == 'ladder';
    final nodes = <StoryNode>[];
    for (final (i, c) in n.children('nodes').indexed) {
      var x = i.toDouble(), y = 0;
      if (c.raw('at') != null) {
        final at = c.list('at');
        if (ladder || at.length != 2 || at[0] is! num || at[1] is! int) {
          c.fail('at', ladder ? 'is only for maps' : 'should be [column, row], and the row a whole number');
        }
        x = (at[0]! as num).toDouble();
        y = at[1]! as int;
      }
      nodes.add(
        StoryNode(
          c.str('id'),
          c.str('label'),
          c.raw('icon') == null ? null : c.oneOf('icon', storyIcons),
          c.oneOf('color', packColors, or: 'blue'),
          x,
          y,
          _lines(c, 'text'),
          c.flag('hidden'),
        ),
      );
      c.done();
    }
    if (nodes.isEmpty) n.fail('nodes', 'needs at least one');
    final ids = {for (final s in nodes) s.id};
    final model = StoryModel(ladder, nodes, _pairs(n, 'links', ids), [
      for (final s in n.children('steps')) _step(s, ids),
    ], n.integer('rows', or: 6));
    if (model.steps.isEmpty) n.fail('steps', 'needs at least one');
    return model;
  }

  static List<String> _lines(Node n, String key) {
    final t = n.textOr(key);
    return t == null || t.isEmpty ? const [] : t.split('\n');
  }

  static String _id(Node n, String key, Set<String> ids) => n.oneOf(key, ids);

  static List<(String, String)> _pairs(Node n, String key, Set<String> ids) {
    if (n.raw(key) == null) return const [];
    return [
      for (final p in n.list(key))
        if (p is List && p.length == 2 && ids.contains(p[0]) && ids.contains(p[1]))
          (p[0] as String, p[1] as String)
        else
          n.fail(key, '$p should be two ids from: ${ids.join(', ')}'),
    ];
  }

  static Set<String> _set(Node n, String key, Set<String> ids) {
    final v = n.stringsOr(key).toSet();
    for (final s in v) {
      if (!ids.contains(s)) n.fail(key, '"$s" is not one of: ${ids.join(', ')}');
    }
    return v;
  }

  static StoryStep _step(Node n, Set<String> ids) {
    final texts = <String, List<String>>{};
    if (n.raw('set') != null) {
      final s = n.child('set');
      for (final k in s.keys) {
        if (!ids.contains(k)) s.fail(k, 'is not one of: ${ids.join(', ')}');
        texts[k] = _lines(s, k);
      }
    }
    final step = StoryStep(
      n.note('note'),
      [
        for (final m in n.childrenOr('move'))
          () {
            final move = StoryMove(
              _id(m, 'from', ids),
              _id(m, 'to', ids),
              m.strOr('label') ?? '',
              m.oneOf('color', packColors, or: 'green'),
              m.flag('lost'),
            );
            m.done();
            return move;
          }(),
      ],
      texts,
      _set(n, 'mark', ids),
      _set(n, 'show', ids),
      _set(n, 'hide', ids),
      _pairs(n, 'link', ids),
      _pairs(n, 'unlink', ids),
      [
        for (final c in n.childrenOr('ask'))
          () {
            final choice = StoryChoice(c.str('label'), [for (final s in c.children('steps')) _step(s, ids)]);
            if (choice.steps.isEmpty) c.fail('steps', 'needs at least one');
            c.done();
            return choice;
          }(),
      ],
    );
    n.done();
    return step;
  }

  final bool ladder;
  final List<StoryNode> nodes;
  final List<(String, String)> links;
  final List<StoryStep> steps;

  /// How much of a ladder shows at once.
  final int visibleRows;

  /// The most lines of text each node ever has, and the longest ladder, so
  /// that the drawing keeps its size.
  final Map<String, int> lines = {};
  int longest = 0;
  int longestNote = 0;

  /// Rows of the map in which something moves sideways and needs a label.
  final Set<int> labelled = {};

  StoryNode node(String id) => nodes.firstWhere((n) => n.id == id);

  void _measure(StoryState s) {
    for (final e in s.texts.entries) {
      final n = e.value.length;
      if (n > (lines[e.key] ?? 0)) lines[e.key] = n;
    }
    if (s.rows.length > longest) longest = s.rows.length;
    if (s.note.length > longestNote) longestNote = s.note.length;
    for (final m in s.moves) {
      final a = node(m.from), b = node(m.to);
      if (a.y == b.y && m.label.isNotEmpty) labelled.add(a.y);
    }
    final next = auto(s);
    if (next != null) _measure(next);
    for (var i = 0; i < s.ask.length; i++) {
      _measure(act(s, i));
    }
  }

  @override
  StoryState get initial => StoryState(
    steps: steps,
    next: 0,
    texts: {for (final n in nodes) n.id: n.text},
    hidden: {
      for (final n in nodes)
        if (n.hidden) n.id,
    },
    links: links,
  );

  @override
  StoryState? auto(StoryState s) => s.next < s.steps.length ? _apply(s, s.steps, s.next) : null;

  @override
  StoryState act(StoryState s, int action) => _apply(s, s.ask[action].steps, 0);

  StoryState _apply(StoryState s, List<StoryStep> steps, int i) {
    final step = steps[i];
    return StoryState(
      steps: steps,
      next: i + 1,
      texts: {...s.texts, ...step.set},
      hidden: {...s.hidden, ...step.hide}..removeAll(step.show),
      links: [
        for (final l in s.links)
          if (!step.unlink.contains(l)) l,
        ...step.link,
      ],
      marks: step.mark,
      moves: step.moves,
      rows: [...s.rows, ...step.moves],
      ask: step.ask,
      note: step.note,
    );
  }
}

const storyIcons = {
  'laptop', 'phone', 'server', 'router', 'switch', 'cloud', 'disk', 'chip', 'memory', 'person', 'lock', 'key', //
  'wifi', 'globe', 'mail', 'file', 'gear', 'clock', 'database', 'shield', 'box', 'queue', 'bell', 'attacker', 'code',
  'table', 'tower',
};
