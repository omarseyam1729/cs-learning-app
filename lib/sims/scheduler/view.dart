import 'package:material_ui/material_ui.dart';

import '../../player/sim_player.dart';
import '../../ui/painting.dart';
import '../../ui/theme.dart';
import 'model.dart';
import 'painter.dart';

class SchedulerView extends StatefulWidget {
  const SchedulerView(this.model, {super.key});
  final SchedulerModel model;

  @override
  State<SchedulerView> createState() => _SchedulerViewState();
}

class _SchedulerViewState extends State<SchedulerView> {
  late final c = SimController<SchedState, SchedAction>(widget.model, stepsPerSecond: 4);
  // Cards that ask for a change ask it of the last task.
  late int _selected = widget.model.specs.length - 1;

  /// The slider while a finger is on it. Recorded as one step on release.
  double? _dragging;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cores = widget.model.cores, show = widget.model.show;
    return SimPlayer<SchedState, SchedAction>(
      controller: c,
      height: (ctx, s) => SchedulerPainter.heightFor(s, cores, Pen.scaleOf(ctx), show: show),
      painter: (ctx, a, b, t) => SchedulerPainter(a, b, t, Palette.of(ctx), Pen.scaleOf(ctx), cores, show: show),
      note: (s) => s.note,
      controls: widget.model.controls.isEmpty ? null : _controls,
    );
  }

  Widget _controls(BuildContext context) {
    final p = Palette.of(context);
    final s = c.state;
    final selected = _selected.clamp(0, s.tasks.length - 1);
    final task = s.tasks[selected];
    final full = s.tasks.length >= SchedulerModel.maxTasks;
    final on = widget.model.controls;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (on.contains('nice')) ...[
          Row(
            children: [
              Text('Change', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final (i, t) in s.tasks.indexed)
                      ChoiceChip(
                        label: Text(t.name),
                        selected: i == selected,
                        showCheckmark: false,
                        selectedColor: p.tasks[i % p.tasks.length],
                        labelStyle: TextStyle(color: i == selected ? Colors.white : p.ink, fontWeight: FontWeight.w700),
                        onSelected: (_) => setState(() => _selected = i),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 62,
                child: Text('nice ${(_dragging ?? task.nice).round()}', style: Theme.of(context).textTheme.bodyMedium),
              ),
              Expanded(
                child: Slider(
                  value: _dragging ?? task.nice.toDouble(),
                  min: -20,
                  max: 19,
                  divisions: 39,
                  label: '${(_dragging ?? task.nice).round()}',
                  onChanged: (v) => setState(() => _dragging = v),
                  semanticFormatterCallback: (v) => 'nice ${v.round()}',
                  onChangeEnd: (v) {
                    _dragging = null;
                    if (v.round() != task.nice) c.act(SetNice(selected, v.round()));
                  },
                ),
              ),
            ],
          ),
        ],
        if (on.contains('add'))
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton(
                onPressed: full ? null : () => c.act(AddTask(sleeper: false)),
                child: const Text('Add a busy loop'),
              ),
              OutlinedButton(
                onPressed: full ? null : () => c.act(AddTask(sleeper: true)),
                child: const Text('Add a sleeper'),
              ),
            ],
          ),
        if (on.contains('timer'))
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Timer interrupt', style: Theme.of(context).textTheme.bodyLarge),
            value: s.timer,
            onChanged: (v) => c.act(SetTimer(v)),
          ),
      ],
    );
  }
}
