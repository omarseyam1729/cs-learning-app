import 'package:material_ui/material_ui.dart';

import '../../player/sim_player.dart';
import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';
import 'painter.dart';

class StoryView extends StatefulWidget {
  const StoryView(this.model, {super.key});
  final StoryModel model;

  @override
  State<StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends State<StoryView> {
  // Slow enough to read the line under the drawing.
  late final c = SimController<StoryState, int>(widget.model, stepsPerSecond: .45);
  late final _asks = _anyAsk(widget.model.steps);

  static bool _anyAsk(List<StoryStep> steps) => steps.any((s) => s.ask.isNotEmpty);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SimPlayer<StoryState, int>(
    controller: c,
    height: (ctx, _) => StoryPainter.heightFor(widget.model, Pen.scaleOf(ctx)),
    painter: (ctx, a, b, t) => StoryPainter(widget.model, a, b, t, Palette.of(ctx), Pen.scaleOf(ctx)),
    note: (s) => s.note,
    noteLines: widget.model.longestNote > 88 ? 3 : 2,
    choices: !_asks ? null : _choices,
  );

  Widget _choices(BuildContext context) => c.state.ask.isEmpty
      ? const SizedBox.shrink()
      : Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (i, a) in c.state.ask.indexed)
              FilledButton(
                onPressed: () {
                  c.pause();
                  c.act(i);
                },
                child: Text(a.label),
              ),
          ],
        );
}
