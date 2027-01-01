import 'package:material_ui/material_ui.dart';

import '../../player/sim_player.dart';
import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';
import 'painter.dart';

class ThreadLabView extends StatefulWidget {
  const ThreadLabView(this.model, {super.key});
  final ThreadLabModel model;

  @override
  State<ThreadLabView> createState() => _ThreadLabViewState();
}

class _ThreadLabViewState extends State<ThreadLabView> {
  late final c = SimController<LabState, LabAction>(widget.model);
  Exploration? _found;
  Map<String, int> _counts = const {};
  static const _runs = 1000;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  void _explore() => setState(() {
    c.pause();
    _found = widget.model.explore();
    _counts = widget.model.sample(_runs);
  });

  String _note(LabState s) {
    final m = widget.model;
    if (m.deadlocked(s)) return '${s.note} Nobody can move: this is a deadlock.';
    if (!s.finished) return s.note;
    final good = m.good(s);
    return '${s.note} All done: ${m.label(s)}${m.expect == null
        ? ''
        : good
        ? ', as intended'
        : ', which is wrong'}.';
  }

  @override
  Widget build(BuildContext context) => SimPlayer<LabState, LabAction>(
    controller: c,
    height: (ctx, _) => ThreadLabPainter.heightFor(widget.model, Pen.scaleOf(ctx)),
    painter: (ctx, a, b, t) => ThreadLabPainter(widget.model, a, b, t, Palette.of(ctx), Pen.scaleOf(ctx)),
    note: _note,
    hint: 'Choose who moves, or press play for random turns.',
    choices: _choices,
    controls: _controls,
  );

  /// True once any ordering has been played to its end.
  bool get _seenEnd {
    final s = c.state;
    return _ended = _ended || s.finished || widget.model.deadlocked(s);
  }

  bool _ended = false;

  /// Every ordering is worth asking for only once you have seen one ending.
  Widget _controls(BuildContext context) => !_seenEnd
      ? const SizedBox.shrink()
      : _found == null
      ? Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _explore,
            icon: const Icon(Icons.account_tree_outlined, size: 18),
            label: const Text('Try every ordering'),
          ),
        )
      : _endings(context, _found!);

  /// Whose instruction runs next.
  Widget _choices(BuildContext context) {
    final p = Palette.of(context);
    final m = widget.model;
    final s = c.state;
    void act(LabAction a) {
      c.pause();
      c.act(a);
    }

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final (i, program) in m.programs.indexed)
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.tasks[i], foregroundColor: Colors.white),
            onPressed: m.canRun(s, i) ? () => act(RunStep(i)) : null,
            child: Text('Step ${program.name}'),
          ),
        for (final (i, program) in m.programs.indexed)
          for (final (slot, e) in s.threads[i].buffer.indexed)
            if (m.canDrain(s, i, slot))
              OutlinedButton(
                onPressed: () => act(DrainStep(i, slot)),
                child: Text('Send ${program.name}’s ${e.name}=${e.value}'),
              ),
      ],
    );
  }

  Widget _endings(BuildContext context, Exploration found) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final n = found.endings.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${n == 1 ? 'Only one ending is' : '$n endings are'} possible'
          '${found.complete ? '' : ' among those I had time to check'}. '
          'Share of $_runs random runs, which is not how often a real machine would do it:',
          style: text.bodySmall,
        ),
        const SizedBox(height: 6),
        for (final e in found.endings)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: (e.good ? p.good : p.bad).soft,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => c.show(e.path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        e.good ? Icons.check : Icons.close,
                        size: 20,
                        color: (e.good ? p.good : p.bad).text,
                        semanticLabel: e.good ? 'intended' : 'wrong',
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          e.label,
                          style: text.bodyMedium!.copyWith(fontFamily: monoFont, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text('${((_counts[e.label] ?? 0) * 100 / _runs).round()}%', style: text.bodyMedium),
                      const SizedBox(width: 10),
                      Text('Watch', style: text.labelLarge!.copyWith(color: p.tone('blue').text)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
