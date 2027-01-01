import 'package:material_ui/material_ui.dart';

import '../player/sim_player.dart';
import '../player/timeline.dart';
import '../ui/painting.dart';
import '../ui/theme.dart';

/// Names and values of a setting the learner may change, and the model each
/// one gives.
class SimSetting<M> {
  const SimSetting(this.label, this.options);
  final String label;

  /// What it says, whether it is the current one of [M], and how to get it.
  final List<(String, bool Function(M), M Function(M))> options;
}

/// A played simulation with a few buttons and settings. Simulations that need
/// more than this have a view of their own.
class PlayerView<M extends SimModel<S, A>, S, A> extends StatefulWidget {
  const PlayerView(
    this.model, {
    super.key,
    required this.height,
    required this.painter,
    required this.note,
    this.stepsPerSecond = 1,
    this.noteLines = 2,
    this.buttons = const [],
    this.settings = const [],
  });

  final M model;
  final double Function(M model, double scale) height;
  final CustomPainter Function(M model, S from, S to, Animation<double> t, Palette p, double scale) painter;
  final String Function(M model, S state) note;
  final double stepsPerSecond;
  final int noteLines;
  final List<(String, A)> buttons;
  final List<SimSetting<M>> settings;

  @override
  State<PlayerView<M, S, A>> createState() => _PlayerViewState<M, S, A>();
}

class _PlayerViewState<M extends SimModel<S, A>, S, A> extends State<PlayerView<M, S, A>> {
  late M model = widget.model;
  late SimController<S, A> c = SimController(model, stepsPerSecond: widget.stepsPerSecond);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  /// A different setting is a different experiment, so start again.
  void _use(M m) {
    final old = c;
    setState(() {
      model = m;
      c = SimController(m, stepsPerSecond: widget.stepsPerSecond);
    });
    old.dispose();
  }

  @override
  Widget build(BuildContext context) => SimPlayer<S, A>(
    key: ObjectKey(c),
    controller: c,
    height: (ctx, _) => widget.height(model, Pen.scaleOf(ctx)),
    painter: (ctx, a, b, t) => widget.painter(model, a, b, t, Palette.of(ctx), Pen.scaleOf(ctx)),
    note: (s) => widget.note(model, s),
    noteLines: widget.noteLines,
    choices: widget.buttons.isEmpty ? null : _buttons,
    controls: widget.settings.isEmpty ? null : _settings,
  );

  Widget _buttons(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (label, action) in widget.buttons) OutlinedButton(onPressed: () => c.act(action), child: Text(label)),
    ],
  );

  Widget _settings(BuildContext context) {
    final p = Palette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in widget.settings)
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (s.label.isNotEmpty) Text('${s.label} ', style: Theme.of(context).textTheme.bodyMedium),
              for (final (name, on, change) in s.options)
                ChoiceChip(
                  label: Text(name),
                  selected: on(model),
                  showCheckmark: false,
                  selectedColor: p.tone('blue').solid,
                  labelStyle: TextStyle(color: on(model) ? Colors.white : p.ink, fontWeight: FontWeight.w600),
                  onSelected: (_) => _use(change(model)),
                ),
            ],
          ),
      ],
    );
  }
}
