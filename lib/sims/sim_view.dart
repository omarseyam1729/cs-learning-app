import 'package:material_ui/material_ui.dart';

import '../content/models.dart';
import '../content/node.dart';
import '../ui/theme.dart';
import 'scheduler/model.dart';
import 'scheduler/view.dart';
import 'threads/model.dart';
import 'threads/view.dart';

/// Turns a sim block into a running simulation. Names match checks.dart.
class SimCard extends StatelessWidget {
  const SimCard(this.block, {super.key});
  final SimBlock block;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final config = Node(block.config, block.sim, Issues());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: p.line, height: 1, thickness: 1),
        const SizedBox(height: 14),
        if (block.title != null) ...[Text(block.title!, style: text.titleMedium), const SizedBox(height: 4)],
        if (block.goal != null) ...[
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Try: ',
                  style: TextStyle(fontWeight: FontWeight.w700, color: p.tone('blue').text),
                ),
                TextSpan(text: block.goal),
              ],
            ),
            style: text.bodyMedium,
          ),
          const SizedBox(height: 12),
        ],
        switch (block.sim) {
          'scheduler' => SchedulerView(SchedulerModel.fromConfig(config)),
          'threads' => ThreadLabView(ThreadLabModel.fromConfig(config)),
          _ => Text('No view for "${block.sim}".'),
        },
        if (block.caption != null) ...[const SizedBox(height: 8), Text(block.caption!, style: text.bodySmall)],
        const SizedBox(height: 14),
        Divider(color: p.line, height: 1, thickness: 1),
      ],
    );
  }
}
