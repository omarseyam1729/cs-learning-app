import 'dart:convert';

import 'models.dart';
import 'node.dart';

/// Returns the text of a file inside the pack, or null if it isn't there.
typedef ReadFile = Future<String?> Function(String path);

class PackResult {
  PackResult(this.pack, this.issues);

  /// Null when pack.json itself can't be used.
  final Pack? pack;
  final Issues issues;
  bool get ok => pack != null && issues.errors.isEmpty;
}

class PackParser {
  PackParser(this.read, this.sims);

  final ReadFile read;

  /// Known simulations, by name.
  final Map<String, SimCheck> sims;
  final Issues issues = Issues();
  final Map<String, Question> _questions = {};
  final Map<String, String> _questionRefs = {}; // id -> where it was used

  Future<PackResult> parse() async {
    final Node? root = await _load('pack.json');
    if (root == null) return PackResult(null, issues);
    final format = issues.guard(() => root.integer('formatVersion'));
    if (format == null) return PackResult(null, issues);
    if (format > supportedFormat) {
      issues.errors.add(
        ContentError(root.at('formatVersion'), 'this pack needs format $format, this app reads up to $supportedFormat'),
      );
      return PackResult(null, issues);
    }

    for (final file in issues.guard(() => root.stringsOr('questions')) ?? <String>[]) {
      await _questionFile(file);
    }
    final glossary = <Term>[];
    final glossaryFile = issues.guard(() => root.strOr('glossary'));
    if (glossaryFile != null) {
      final n = await _load(glossaryFile);
      if (n != null) {
        for (final t in issues.guard(() => n.children('terms')) ?? <Node>[]) {
          issues.guard(() {
            glossary.add(Term(t.str('word'), t.text('meaning')));
            t.done();
          });
        }
      }
    }

    final groups = <LessonGroup>[];
    for (final g in issues.guard(() => root.children('groups')) ?? <Node>[]) {
      final head = issues.guard(() => (g.str('title'), g.list('lessons')));
      if (head == null) continue;
      g.done();
      final lessons = <Lesson>[];
      for (final (i, entry) in head.$2.indexed) {
        // A file name, or a few words about a lesson that isn't written yet.
        final lesson = entry is String
            ? await _lessonFile(entry)
            : issues.guard(() => _planned(Node(entry, '${g.at('lessons')}[${i + 1}]', issues)));
        if (lesson != null) lessons.add(lesson);
      }
      groups.add(LessonGroup(head.$1, lessons));
    }

    final pack = issues.guard(
      () => Pack(
        id: root.str('id'),
        title: root.str('title'),
        subtitle: root.strOr('subtitle') ?? '',
        version: root.integer('version'),
        color: root.oneOf('color', packColors, or: 'blue'),
        icon: root.oneOf('icon', packIcons, or: 'book'),
        groups: groups,
        questions: _questions,
        glossary: glossary,
      ),
    );
    root.done();
    if (pack != null) _crossCheck(pack);
    return PackResult(pack, issues);
  }

  void _crossCheck(Pack pack) {
    final ids = <String>{};
    for (final l in pack.contents) {
      if (!ids.add(l.id)) {
        issues.errors.add(ContentError(l.id, 'two lessons share this id'));
      }
    }
    for (final l in pack.lessons) {
      for (final need in l.needs) {
        // "net.tcp" from the OS pack is fine, it lives in another pack.
        if (need.startsWith('${pack.id}.') && !ids.contains(need)) {
          issues.errors.add(ContentError('${l.id} > needs', 'there is no lesson "$need"'));
        }
      }
    }
    for (final MapEntry(key: id, value: where) in _questionRefs.entries) {
      if (!_questions.containsKey(id)) {
        issues.errors.add(ContentError(where, 'there is no question "$id"'));
      }
    }
  }

  /// Arrows, box drawing, ticks, and most raised or lowered digits.
  static final _noGlyph = RegExp('[\u2070\u2074-\u209F\u2190-\u21FF\u2500-\u27BF]');

  Future<Node?> _load(String file) async {
    // The app's font has the Greek letter mu but not the micro sign, which
    // looks the same and is what most keyboards type.
    final text = (await read(file))?.replaceAll('\u00B5', '\u03BC');
    if (text == null) {
      issues.errors.add(ContentError(file, 'file not found'));
      return null;
    }
    final odd = _noGlyph.firstMatch(text)?[0];
    if (odd != null) {
      issues.warnings.add(
        ContentError(file, 'the app\'s font has no "$odd". Arrows can be words, powers can be written 2^16'),
      );
    }
    try {
      return Node(jsonDecode(text), file, issues);
    } on FormatException catch (e) {
      final before = text.substring(0, (e.offset ?? 0).clamp(0, text.length));
      final line = '\n'.allMatches(before).length + 1;
      issues.errors.add(ContentError('$file line $line', 'not valid JSON: ${e.message}'));
    } on ContentError catch (e) {
      issues.errors.add(e);
    }
    return null;
  }

  // Questions ----------------------------------------------------------------

  Future<void> _questionFile(String file) async {
    final root = await _load(file);
    if (root == null) return;
    for (final n in issues.guard(() => root.children('questions')) ?? <Node>[]) {
      issues.guard(() => _addQuestion(n));
    }
    root.done();
  }

  Question _addQuestion(Node n) {
    final q = _question(n);
    n.done();
    if (_questions.containsKey(q.id)) n.fail('id', 'two questions share the id "${q.id}"');
    return _questions[q.id] = q;
  }

  Question _question(Node n) {
    final id = n.str('id');
    final prompt = n.text('prompt');
    final type = n.oneOf('type', {'choice', 'multi', 'number', 'order', 'line', 'recall'});
    final explain = n.text(type == 'recall' ? 'answer' : 'explain');
    switch (type) {
      case 'choice' || 'multi':
        final options = n.strings('options');
        if (options.length < 2) n.fail('options', 'needs at least two');
        int index(String letter, String key) {
          final i = letter.length == 1 ? letter.codeUnitAt(0) - 65 : -1;
          if (i < 0 || i >= options.length) {
            n.fail(key, '"$letter" should be a letter from A to ${String.fromCharCode(64 + options.length)}');
          }
          return i;
        }
        final correct = type == 'choice'
            ? {index(n.str('answer'), 'answer')}
            : {for (final l in n.strings('answers')) index(l, 'answers')};
        if (correct.isEmpty) n.fail('answers', 'needs at least one');
        return ChoiceQuestion(id, prompt, explain, options, correct, type == 'multi');
      case 'number':
        return NumberQuestion(
          id,
          prompt,
          explain,
          n.number('answer').toDouble(),
          (n.numberOr('tolerance') ?? 0).toDouble(),
          n.strOr('unit'),
        );
      case 'order':
        final items = n.strings('items');
        if (items.length < 3) n.fail('items', 'needs at least three');
        return OrderQuestion(id, prompt, explain, items);
      case 'line':
        final lines = n.strings('code');
        final correct = _lineNumbers(n, 'answers', lines.length);
        if (correct.isEmpty) n.fail('answers', 'needs at least one line number');
        return LineQuestion(id, prompt, explain, lines, correct.toSet());
      default:
        return RecallQuestion(id, prompt, explain);
    }
  }

  List<int> _lineNumbers(Node n, String key, int lineCount) {
    if (n.raw(key) == null) return const [];
    return [
      for (final v in n.list(key))
        if (v is int && v >= 1 && v <= lineCount) v else n.fail(key, '$v is not a line from 1 to $lineCount'),
    ];
  }

  // Lessons ------------------------------------------------------------------

  Lesson _planned(Node n) {
    final lesson = Lesson(id: n.str('id'), title: n.str('title'), covers: n.strings('covers'));
    n.done();
    return lesson;
  }

  Future<Lesson?> _lessonFile(String file) async {
    final n = await _load(file);
    if (n == null) return null;
    final cards = [for (final c in issues.guard(() => n.children('cards')) ?? <Node>[]) _card(c)];
    final lesson = issues.guard(() {
      if (cards.isEmpty && n.has('cards')) n.fail('cards', 'needs at least one card');
      return Lesson(
        id: n.str('id'),
        title: n.str('title'),
        minutes: n.integer('minutes'),
        needs: n.stringsOr('needs'),
        remember: n.stringsOr('remember'),
        cards: cards,
      );
    });
    n.done();
    return lesson;
  }

  LessonCard _card(Node n) {
    List<Block> blocks(List<Node> nodes) => [
      for (final b in nodes) issues.guard(() => _block(b)) ?? UnknownBlock('broken'),
    ];
    final card = LessonCard(
      issues.guard<String?>(() => n.strOr('title')),
      blocks(issues.guard(() => n.children('blocks')) ?? []),
      blocks(issues.guard(() => n.childrenOr('more')) ?? []),
    );
    n.done();
    var words = 0;
    for (final b in card.blocks) {
      final text = switch (b) {
        TextBlock() => b.md,
        CalloutBlock() => b.md,
        CompareBlock() => '${b.left.md} ${b.right.md}',
        _ => '',
      };
      words += text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    }
    if (words > LessonCard.maxWords) {
      issues.warnings.add(
        ContentError(n.path, 'has $words words, which is a lot for one card. Aim for ${LessonCard.maxWords} or fewer'),
      );
    }
    return card;
  }

  Block _block(Node n) {
    final type = n.str('type');
    final Block block;
    switch (type) {
      case 'text':
        block = TextBlock(n.text('md'));
      case 'callout':
        block = CalloutBlock(n.oneOf('style', CalloutBlock.styles), n.strOr('title'), n.text('md'));
      case 'code':
        final code = n.text('code');
        final long = code.split('\n').where((l) => l.length > 37).firstOrNull;
        if (long != null) {
          issues.warnings.add(ContentError(n.at('code'), 'longer than 37 letters, so a phone cuts it off: "$long"'));
        }
        block = CodeBlock(
          code,
          lang: n.strOr('lang'),
          caption: n.strOr('caption'),
          output: n.flag('output'),
          highlight: _lineNumbers(n, 'highlight', '\n'.allMatches(code).length + 1),
        );
      case 'table':
        final head = n.strings('head');
        final rows = <List<String>>[];
        for (final (i, r) in n.list('rows').indexed) {
          if (r is! List || r.length != head.length || r.any((c) => c is! String)) {
            throw ContentError('${n.at('rows')}[${i + 1}]', 'should be a list of ${head.length} texts, like "head"');
          }
          rows.add(r.cast<String>());
        }
        block = TableBlock(head, rows, n.strOr('caption'));
      case 'compare':
        CompareSide side(String key) {
          final s = n.child(key);
          final out = CompareSide(s.str('title'), s.text('md'));
          s.done();
          return out;
        }
        block = CompareBlock(side('left'), side('right'), n.strOr('caption'));
      case 'layers':
        block = LayersBlock([
          for (final r in n.children('rows'))
            LayerRow(r.str('label'), r.strOr('note'), r.raw('color') == null ? null : r.oneOf('color', packColors)),
        ], n.strOr('caption'));
      case 'bars':
        final log = n.flag('log');
        block = BarsBlock([for (final r in n.children('rows')) _bar(r, log)], log, n.strOr('caption'));
      case 'question':
        // Either a reference, or the question itself written in place.
        if (n.has('ref')) {
          final ref = n.str('ref');
          _questionRefs[ref] = n.at('ref');
          block = QuestionBlock(ref);
        } else {
          final q = n.child('question');
          block = QuestionBlock(_addQuestion(q).id);
        }
      case 'sim':
        final sim = n.str('sim');
        final config = n.child('config');
        final check = sims[sim];
        if (check == null) {
          issues.warnings.add(ContentError(n.at('sim'), 'this app has no simulation called "$sim"'));
          block = UnknownBlock('sim: $sim');
        } else {
          check(config);
          config.done();
          block = SimBlock(sim, n.raw('config') as Map<String, Object?>);
        }
      default:
        issues.warnings.add(ContentError(n.at('type'), 'this app has no block called "$type"'));
        return UnknownBlock(type);
    }
    block.wait = n.flag('wait');
    if (block is TableBlock || block is LayersBlock || block is BarsBlock) block.oneByOne = n.flag('oneByOne');
    n.done();
    return block;
  }

  BarRow _bar(Node r, bool log) {
    final v = r.number('value').toDouble();
    if (v < 0 || (log && v <= 0)) r.fail('value', log ? 'must be above 0 on a log scale' : "can't be negative");
    return BarRow(r.str('label'), v, r.str('display'), r.oneOf('color', packColors, or: 'blue'));
  }
}
