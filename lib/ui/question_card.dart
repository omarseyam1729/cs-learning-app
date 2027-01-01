import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import 'md.dart';
import 'theme.dart';

/// Answer first, then see the verdict. The result goes to [Progress].
class QuestionCard extends StatefulWidget {
  const QuestionCard(this.question, {super.key, this.onAnswered});
  final Question question;
  final ValueChanged<bool>? onAnswered;

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  final Set<int> _picked = {};
  final _number = TextEditingController();

  /// Indexes into the items of an [OrderQuestion], as shown.
  late final List<int> _order;

  /// Null until answered.
  bool? _right;
  bool _revealed = false;

  Question get q => widget.question;
  bool get _done => _right != null;

  @override
  void initState() {
    super.initState();
    final question = q;
    _order = question is OrderQuestion ? List.generate(question.items.length, (i) => i) : [];
    // The same question is always shuffled the same way, and never solved.
    final random = Random(q.id.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0xffffff));
    while (_order.length > 1 && _sorted) {
      _order.shuffle(random);
    }
  }

  bool get _sorted => [for (final (i, v) in _order.indexed) i == v].every((x) => x);

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _finish(bool right) {
    setState(() => _right = right);
    AppScope.of(context).progress.answered(q.id, right: right);
    widget.onAnswered?.call(right);
  }

  double? get _typed => double.tryParse(_number.text.trim().replaceAll(',', ''));

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final question = q;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          question is RecallQuestion ? 'Recall' : 'Your guess',
          style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700, color: p.tone('blue').text),
        ),
        const SizedBox(height: 6),
        Md(q.prompt, style: text.titleLarge!.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 18),
        ...switch (question) {
          ChoiceQuestion() => _choice(question),
          LineQuestion() => _lines(question),
          NumberQuestion() => _numeric(question),
          OrderQuestion() => _ordering(question),
          RecallQuestion() => _recall(),
        },
        if (_done) _verdict(context),
      ],
    );
  }

  Widget _check(bool enabled, bool Function() isRight) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: FilledButton(onPressed: enabled ? () => _finish(isRight()) : null, child: const Text('Check')),
  );

  List<Widget> _choice(ChoiceQuestion c) => [
    for (final (i, option) in c.options.indexed)
      // Afterwards only the right answers and yours stay, to make room.
      if (!_done || c.correct.contains(i) || _picked.contains(i))
        _Option(
          letter: String.fromCharCode(65 + i),
          text: option,
          picked: _picked.contains(i),
          correct: _done ? c.correct.contains(i) : null,
          onTap: _done
              ? null
              : () {
                  if (c.multi) {
                    setState(() => _picked.contains(i) ? _picked.remove(i) : _picked.add(i));
                  } else {
                    _picked.add(i);
                    _finish(c.correct.contains(i));
                  }
                },
        ),
    if (c.multi && !_done)
      _check(_picked.isNotEmpty, () => _picked.length == c.correct.length && _picked.containsAll(c.correct)),
  ];

  List<Widget> _lines(LineQuestion l) {
    final p = Palette.of(context);
    return [
      for (final (i, line) in l.lines.indexed)
        Semantics(
          button: !_done,
          child: InkWell(
            onTap: _done
                ? null
                : () {
                    _picked.add(i + 1);
                    _finish(l.correct.contains(i + 1));
                  },
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              color: _done && l.correct.contains(i + 1)
                  ? p.good.soft
                  : _picked.contains(i + 1)
                  ? p.bad.soft
                  : p.card,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  line,
                  style: TextStyle(fontFamily: monoFont, fontSize: 13.5, color: p.ink),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _numeric(NumberQuestion n) => [
    TextField(
      controller: _number,
      enabled: !_done,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      decoration: InputDecoration(labelText: 'Your answer', suffixText: n.unit, border: const OutlineInputBorder()),
      onChanged: (_) => setState(() {}),
    ),
    if (!_done) _check(_typed != null, () => n.accepts(_typed!)),
  ];

  List<Widget> _ordering(OrderQuestion o) {
    final p = Palette.of(context);
    void move(int i, int by) => setState(() {
      final v = _order.removeAt(i);
      _order.insert(i + by, v);
    });
    Widget row(int item, {required Color color, required List<Widget> trailing}) => Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Md(o.items[item], style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: 16)),
            ),
          ),
          ...trailing,
        ],
      ),
    );
    // Afterwards only the right order is worth seeing. Green ones were in place.
    if (_done) {
      return [
        for (var i = 0; i < o.items.length; i++)
          row(
            i,
            color: _order[i] == i ? p.good.soft : p.card,
            trailing: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Text('${i + 1}', style: Theme.of(context).textTheme.titleMedium),
              ),
            ],
          ),
      ];
    }
    return [
      for (final (i, item) in _order.indexed)
        row(
          item,
          color: p.card,
          trailing: [
            IconButton(
              tooltip: 'Move up',
              onPressed: i == 0 ? null : () => move(i, -1),
              icon: const Icon(Icons.arrow_upward, size: 20),
            ),
            IconButton(
              tooltip: 'Move down',
              onPressed: i == _order.length - 1 ? null : () => move(i, 1),
              icon: const Icon(Icons.arrow_downward, size: 20),
            ),
          ],
        ),
      _check(true, () => _sorted),
    ];
  }

  List<Widget> _recall() => [
    if (!_revealed)
      OutlinedButton(onPressed: () => setState(() => _revealed = true), child: const Text('Show the answer')),
    if (_revealed && !_done) ...[
      Md(q.explain),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(onPressed: () => _finish(false), child: const Text('Not yet')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(onPressed: () => _finish(true), child: const Text('I knew it')),
          ),
        ],
      ),
    ],
  ];

  Widget _verdict(BuildContext context) {
    final p = Palette.of(context);
    final question = q;
    final tone = _right! ? p.good : p.bad;
    final headline = switch (question) {
      RecallQuestion() => _right! ? 'Good. It will come back later.' : 'It will come back tomorrow.',
      NumberQuestion() when !_right! =>
        'Not quite: ${_plain(question.answer)}${question.unit == null ? '' : ' ${question.unit}'}',
      LineQuestion() when !_right! => 'Not that line',
      OrderQuestion() when !_right! => 'Not quite. This is the right order',
      _ => _right! ? 'Right' : 'Not quite',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(headline, style: Theme.of(context).textTheme.titleMedium!.copyWith(color: tone.text)),
          ),
          const SizedBox(height: 8),
          Md(q.explain),
        ],
      ),
    );
  }

  static String _plain(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

class _Option extends StatelessWidget {
  const _Option({
    required this.letter,
    required this.text,
    required this.picked,
    required this.correct,
    required this.onTap,
  });
  final String letter, text;
  final bool picked;

  /// Null before the answer is given.
  final bool? correct;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final tone = correct == true
        ? p.good
        : picked && correct == false
        ? p.bad
        : picked
        ? p.tone('blue')
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: tone?.soft ?? p.card,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    letter,
                    style: Theme.of(context).textTheme.bodyLarge!
                        .copyWith(fontWeight: FontWeight.w700, color: tone?.text ?? p.tone('blue').text),
                  ),
                ),
                Expanded(child: Md(text)),
                if (correct == true) Icon(Icons.check, color: p.good.text, semanticLabel: 'right answer'),
                if (picked && correct == false) Icon(Icons.close, color: p.bad.text, semanticLabel: 'your answer'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
