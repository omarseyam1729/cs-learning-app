import 'package:material_ui/material_ui.dart';

import '../content/models.dart';
import '../content/node.dart';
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
    final config = Node(block.config, block.sim, Issues());
    return switch (block.sim) {
      'scheduler' => SchedulerView(SchedulerModel.fromConfig(config)),
      'threads' => ThreadLabView(ThreadLabModel.fromConfig(config)),
      _ => Text('No view for "${block.sim}".'),
    };
  }
}
